import Foundation

/// Higher-level CM service calls used by the downloader and search.
public actor SteamContentClient {
    private let session: SteamCMSession
    private let directory: SteamDirectoryClient

    public init(session: SteamCMSession, directory: SteamDirectoryClient) {
        self.session = session
        self.directory = directory
    }

    public func contentServers(cellId: UInt32 = 0, maxServers: UInt32 = 20) async throws -> [CdnServer] {
        do {
            let response = try await session.callService(
                method: "ContentServerDirectory.GetServersForSteamPipe#1",
                request: SteamMessages.serversForSteamPipe(cellId: cellId, maxServers: maxServers)
            )
            return response.repeatedMessages(1).map { info in
                CdnServer(
                    type: info.string(1),
                    sourceId: info.int32(2),
                    cellId: info.int32(3),
                    load: info.int32(4),
                    weightedLoad: info.float(5),
                    numEntriesInClientList: info.int32(6),
                    steamChinaOnly: info.bool(7),
                    host: info.string(8),
                    vHost: info.string(9),
                    useAsProxy: info.bool(10),
                    proxyRequestPathTemplate: info.string(11).nonEmpty,
                    httpsSupport: info.string(12),
                    allowedAppIds: info.repeatedUInt64Flexible(13).map { UInt32(truncatingIfNeeded: $0) },
                    priorityClass: UInt32(truncatingIfNeeded: info.uint64(15))
                )
            }
        } catch {
            // The websocket method may be refused on some networks; the plain
            // directory API returns the same content server list.
            return try await directory.loadContentServers(cellId: cellId, maxCount: maxServers)
        }
    }

    public func manifestRequestCode(appId: UInt32, depotId: UInt32, manifestId: UInt64) async throws -> UInt64 {
        let response = try await session.callService(
            method: "ContentServerDirectory.GetManifestRequestCode#1",
            request: SteamMessages.manifestRequestCode(appId: appId, depotId: depotId, manifestId: manifestId)
        )
        return response.uint64(1)
    }

    public func cdnAuthToken(appId: UInt32, depotId: UInt32, host: String) async throws -> CdnAuthToken {
        let response = try await session.callService(
            method: "ContentServerDirectory.GetCDNAuthToken#1",
            request: SteamMessages.cdnAuthToken(appId: appId, depotId: depotId, hostName: host)
        )
        let rawToken = response.string(1).trimmingCharacters(in: .whitespacesAndNewlines)
        let token = rawToken.hasPrefix("?") ? String(rawToken.dropFirst()) : rawToken
        return CdnAuthToken(
            token: token,
            expiration: Date(timeIntervalSince1970: TimeInterval(response.uint32(2)))
        )
    }
}

public struct SteamPublishedFileQuery: Sendable {
    public var appId: UInt32
    public var searchText: String
    public var page: Int
    public var pageSize: Int
    public var language: Int32
    public var queryType: Int32

    public init(
        appId: UInt32,
        searchText: String,
        page: Int = 1,
        pageSize: Int = 30,
        language: Int32 = 6,
        queryType: Int32 = 12
    ) {
        self.appId = appId
        self.searchText = searchText
        self.page = page
        self.pageSize = pageSize
        self.language = language
        self.queryType = queryType
    }
}

public struct SteamPublishedFileItem: Sendable {
    public let publishedFileId: UInt64
    public let appId: UInt32
    public let title: String
    public let description: String
    public let previewUrl: String
    public let creatorSteamId: UInt64
    public let fileSizeBytes: Int64
    public let subscriptions: Int
    public let lifetimeSubscriptions: Int
    public let views: Int
    public let timeCreated: Int64
    public let timeUpdated: Int64
}

public struct SteamPublishedFileQueryResult: Sendable {
    public let total: Int
    public let items: [SteamPublishedFileItem]
    public let nextCursor: String?
}

public struct SteamPublishedFileClient {
    private let directory: SteamDirectoryClient

    public init(directory: SteamDirectoryClient = SteamDirectoryClient()) {
        self.directory = directory
    }

    public func queryFiles(account: SteamAccountSession, query: SteamPublishedFileQuery) async throws -> SteamPublishedFileQueryResult {
        let servers = try await directory.loadCMServers()
        let session = SteamCMSession()
        defer { Task { await session.close() } }
        try await session.logon(servers, account: account)
        let response = try await session.callService(
            method: "PublishedFile.QueryFiles#1",
            request: SteamMessages.queryFiles(
                appId: query.appId,
                searchText: query.searchText,
                page: query.page,
                pageSize: query.pageSize,
                language: query.language,
                queryType: query.queryType
            )
        )
        let items = response.repeatedMessages(2).compactMap { detail -> SteamPublishedFileItem? in
            let id = detail.uint64(2)
            guard id > 0 else { return nil }
            let shortDescription = detail.string(18)
            return SteamPublishedFileItem(
                publishedFileId: id,
                appId: detail.uint32(5),
                title: detail.string(16),
                description: shortDescription.isEmpty ? detail.string(17) : shortDescription,
                previewUrl: detail.string(11),
                creatorSteamId: detail.uint64(3),
                fileSizeBytes: Int64(detail.uint64(8)),
                subscriptions: Int(detail.uint32(36)),
                lifetimeSubscriptions: Int(detail.uint32(39)),
                views: Int(detail.uint32(42)),
                timeCreated: Int64(detail.uint32(19)),
                timeUpdated: Int64(detail.uint32(20))
            )
        }
        return SteamPublishedFileQueryResult(
            total: Int(response.uint32(1)),
            items: items,
            nextCursor: response.string(3).nonEmpty
        )
    }
}
