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
        if session == nil {
            session = SteamCMSession(logger: { _ in })
        }
        guard let session else {
            return SteamCMSession(logger: { _ in })
        }
        let identity = account?.accountName ?? "anonymous"
        if loggedInAccount != identity, await session.session == nil {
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
        }
        return session
    }

    public func details(appId: UInt32, publishedFileId: UInt64, account: StoredAccount?) async throws -> PublishedFileDetails {
        let session = await sessionIfAvailable(account: account)
        do {
            let list = try await resolver.detailsViaCM(
                session: session,
                appId: appId,
                publishedFileIds: [publishedFileId]
            )
            if let details = list.first { return details }
        } catch {
            // Fall through to the WebAPI.
        }
        return try await resolver.resolve(appId: appId, publishedFileId: publishedFileId)
    }

    public func browse(
        appId: UInt32,
        page: UInt32,
        searchText: String?,
        account: StoredAccount?
    ) async throws -> [PublishedFileDetails] {
        let session = await sessionIfAvailable(account: account)
        if await session.session == nil {
            throw SteamProtocolError.transport(lastConnectionError
                ?? "无法连接 Steam CM 节点，当前网络可能被拦截，请开启加速器或代理后重试")
        }
        do {
            return try await resolver.queryFilesViaCM(
                session: session,
                appId: appId,
                page: page,
                perPage: 30,
                searchText: searchText,
                queryType: 1
            )
        } catch {
            throw error
        }
    }

    public func close() async {
        if let session {
            await session.close()
        }
        session = nil
        loggedInAccount = nil
    }
}
