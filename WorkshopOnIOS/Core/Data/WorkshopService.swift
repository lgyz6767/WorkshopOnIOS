import Foundation

/// Keeps one Steam CM session around for workshop browsing and item lookups.
/// The session is anonymous unless an account has been stored.
public actor WorkshopService {
    private let directory: SteamDirectoryClient
    private let resolver: PublishedFileResolver
    private let http: HTTPClient
    private var session: SteamCMSession?
    private var loggedInAccount: String?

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
            if let account {
                if let servers = try? await directory.loadCMServers() {
                    _ = try? await session.logon(servers, account: account.session)
                    loggedInAccount = identity
                }
            } else {
                if let servers = try? await directory.loadCMServers() {
                    _ = try? await session.logonAnonymous(servers)
                    loggedInAccount = identity
                }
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
