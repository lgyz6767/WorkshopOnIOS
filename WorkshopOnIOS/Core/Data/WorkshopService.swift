import Foundation

/// Keeps one Steam CM session around for workshop browsing and item lookups.
/// The session is anonymous unless an account has been stored.
public actor WorkshopService {
    private let directory: SteamDirectoryClient
    private let resolver: PublishedFileResolver
    private let http: HTTPClient
    private var session: SteamCMSession?
    private var loggedInAccount: String?
    /// 最近一次连接/登录失败的原始原因，用来替代笼统的“会话尚未连接”。
    public private(set) var lastConnectionError: String?

    public init(
        directory: SteamDirectoryClient = SteamDirectoryClient(),
        resolver: PublishedFileResolver = PublishedFileResolver(),
        http: HTTPClient = HTTPClient()
    ) {
        self.directory = directory
        self.resolver = resolver
        self.http = http
    }

    public func sessionIfAvailable(account: StoredAccount?) async -> SteamCMSession {
        let identity = account?.accountName ?? "anonymous"
        // 关键：判定依据是“会话现在还能用吗”，而不是“以前登录过吗”。
        // 旧逻辑只看 loggedInAccount，导致首次连上后 socket 被服务端断开也永远不再重连，
        // 第二次进页面/搜索就只剩超时。
        let alive = await session?.isLoggedOn ?? false
        let identityMatches = loggedInAccount == identity

        if alive && identityMatches, let session {
            return session
        }

        if session == nil {
            session = SteamCMSession(logger: { _ in })
        }
        guard let session else {
            return SteamCMSession(logger: { _ in })
        }

        await session.reset()
        loggedInAccount = nil
        do {
            let servers = try await directory.loadCMServers()
            if let account {
                _ = try await session.logon(servers, account: account.session)
            } else {
                _ = try await session.logonAnonymous(servers)
            }
            loggedInAccount = identity
            lastConnectionError = nil
        } catch {
            lastConnectionError = (error as? LocalizedError)?.errorDescription ?? String(describing: error)
        }
        return session
    }

    /// 超时/断连类错误值得重建会话再试一次；业务错误（EResult）不该重试。
    private static func isRetryable(_ error: Error) -> Bool {
        switch error {
        case SteamProtocolError.notConnected, SteamProtocolError.timeout, SteamProtocolError.transport:
            return true
        default:
            return false
        }
    }

    public func details(appId: UInt32, publishedFileId: UInt64, account: StoredAccount?) async throws -> PublishedFileDetails {
        var session = await sessionIfAvailable(account: account)
        for attempt in 0..<2 {
            do {
                let list = try await resolver.detailsViaCM(
                    session: session,
                    appId: appId,
                    publishedFileIds: [publishedFileId]
                )
                if let details = list.first { return details }
                break
            } catch {
                if attempt == 0, Self.isRetryable(error) {
                    await session.reset()
                    loggedInAccount = nil
                    session = await sessionIfAvailable(account: account)
                    continue
                }
                break
            }
        }
        // CM 不通时退到 WebAPI（需要 clean 网络才能连 api.steampowered.com）。
        return try await resolver.resolve(appId: appId, publishedFileId: publishedFileId)
    }

    public func browse(
        appId: UInt32,
        page: UInt32,
        searchText: String?,
        account: StoredAccount?,
        queryType: UInt32 = 2,
        days: UInt32 = 0
    ) async throws -> [PublishedFileDetails] {
        var session = await sessionIfAvailable(account: account)
        do {
            let first = try await query(session, appId: appId, page: page, searchText: searchText, queryType: queryType, days: days)
            if !first.isEmpty { return first }
            // 部分 query_type 在 CM 上会稳定返回 0 条（实测 2/4/5/7/8）。
            // 与其把空列表丢给用户，不如换一个一定可用的排序再查一次。
            if page == 1, let fallback = try? await query(
                session, appId: appId, page: page,
                searchText: searchText,
                queryType: searchText == nil ? 1 : 12,
                days: 0
            ), !fallback.isEmpty {
                return fallback
            }
            return first
        } catch {
            guard Self.isRetryable(error) else { throw error }
            // 半开连接在第二次进入页面时最常见：重建会话后重试一次。
            await session.reset()
            loggedInAccount = nil
            session = await sessionIfAvailable(account: account)
            do {
                return try await query(session, appId: appId, page: page, searchText: searchText, queryType: queryType, days: days)
            } catch {
                // CM 两次都不通时，用 WebAPI 兜底（HTTPS 走不同链路，常常还能通）。
                if let list = try? await resolver.queryFilesViaWeb(
                    appId: appId,
                    page: page,
                    perPage: 30,
                    searchText: searchText,
                    queryType: queryType,
                    days: days
                ), !list.isEmpty {
                    return list
                }
                if await session.session == nil {
                    throw SteamProtocolError.transport(lastConnectionError
                        ?? "无法连接 Steam CM 节点，当前网络可能被拦截，请开启加速器或代理后重试")
                }
                throw error
            }
        }
    }

    private func query(
        _ session: SteamCMSession,
        appId: UInt32,
        page: UInt32,
        searchText: String?,
        queryType: UInt32 = 2,
        days: UInt32 = 0
    ) async throws -> [PublishedFileDetails] {
        if await session.session == nil {
            throw SteamProtocolError.transport(lastConnectionError
                ?? "无法连接 Steam CM 节点，当前网络可能被拦截，请开启加速器或代理后重试")
        }
        return try await resolver.queryFilesViaCM(
            session: session,
            appId: appId,
            page: page,
            perPage: 30,
            searchText: searchText,
            queryType: queryType,
            days: days
        )
    }

    // MARK: - 列表（网页优先，CM 兜底）

    /// 列表来源，用来在界面上一句话交代「数据是从哪条路来的」。
    public enum BrowseSource: String, Sendable {
        case community = "社区页面"
        case cm = "Steam CM"
        case webApi = "WebAPI"
        case none = "无"
    }

    public struct BrowseResult: Sendable {
        public let items: [PublishedFileDetails]
        public let hasNext: Bool
        public let source: BrowseSource
        public let note: String?
    }

    /// 列表双通道并行：一路抓 steamcommunity.com 的工坊页（安卓原版做法，
    /// 排序/时间窗/搜索/分页全是网页参数），一路走 CM QueryFiles。
    /// 谁先拿到非空列表就用谁 —— 国内网页被墙时 CM 先回，网页能通时就是安卓同款结果。
    public func browsePage(
        appId: UInt32,
        page: UInt32,
        searchText: String?,
        account: StoredAccount?,
        sortValue: String,
        days: Int?,
        language: String
    ) async -> BrowseResult {
        var notes: [String] = []
        let browser = CommunityWorkshopBrowser(http: http)

        let queryType: UInt32
        switch sortValue {
        case "trend": queryType = 3
        case "totaluniquesubscribers": queryType = 13
        default: queryType = 1
        }
        let isSearch = (searchText?.isEmpty == false)

        do {
            return try await withThrowingTaskGroup(of: BrowseResult?.self) { group in
                group.addTask {
                    let result = try await browser.browse(
                        appId: appId,
                        searchText: searchText ?? "",
                        sort: sortValue,
                        days: days,
                        page: Int(page),
                        language: language
                    )
                    guard !result.items.isEmpty else { return nil }
                    return BrowseResult(items: result.items, hasNext: result.hasNext, source: .community, note: nil)
                }
                group.addTask {
                    let items = try await self.browse(
                        appId: appId,
                        page: page,
                        searchText: searchText,
                        account: account,
                        queryType: isSearch ? 12 : queryType,
                        days: UInt32(max(0, days ?? 0))
                    )
                    guard !items.isEmpty else { return nil }
                    var list = items
                    if sortValue == "lastupdated" { list.sort { $0.timeUpdated > $1.timeUpdated } }
                    return BrowseResult(
                        items: list,
                        hasNext: Int(page) < 5,
                        source: .cm,
                        note: nil
                    )
                }

                while let result = try await group.next() {
                    if let result {
                        group.cancelAll()
                        return result
                    }
                    notes.append("一路通道返回 0 条")
                }
                return BrowseResult(items: [], hasNext: false, source: .none, note: nil)
            }
        } catch {
            return BrowseResult(
                items: [],
                hasNext: false,
                source: .none,
                note: "\(Self.short(error))"
            )
        }
    }

    private static func short(_ error: Error) -> String {
        if let error = error as? SteamProtocolError { return error.errorDescription ?? "\(error)" }
        if let error = error as? WorkshopError { return error.errorDescription ?? "\(error)" }
        return error.localizedDescription
    }

    public func close() async {
        if let session {
            await session.close()
        }
        session = nil
        loggedInAccount = nil
    }
}
