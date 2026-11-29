import Foundation

public struct SteamCdnServerPool: Sendable {
    public let proxyServer: CdnServer?
    public let downloadServers: [CdnServer]
}

public final class SteamCdnTransport: @unchecked Sendable {
    private let http: HTTPClient

    public init(http: HTTPClient = HTTPClient()) {
        self.http = http
    }

    public func buildServerPool(appId: UInt32, contentServers: [CdnServer]) -> SteamCdnServerPool {
        let proxy = contentServers.first { $0.useAsProxy }
        var downloadServers: [CdnServer] = []
        let eligible = contentServers
            .filter { $0.allowedAppIds.isEmpty || $0.allowedAppIds.contains(appId) }
            .filter { $0.type == "SteamCache" || $0.type == "CDN" }
            .sorted { $0.weightedLoad < $1.weightedLoad }
        for server in eligible {
            // Weight entries by how many times Steam lists them for this cell.
            let weight = max(Int(server.numEntriesInClientList), 0)
            for _ in 0 ..< weight {
                downloadServers.append(server)
            }
        }
        return SteamCdnServerPool(proxyServer: proxy, downloadServers: downloadServers)
    }

    public func requestBytes(
        server: CdnServer,
        path: String,
        query: String?,
        proxyServer: CdnServer?,
        resolveAuthToken: (@Sendable (String) async throws -> String)? = nil
    ) async throws -> Data {
        var lastError: Error?
        for endpoint in server.requestEndpoints {
            do {
                return try await requestBytes(
                    server: server,
                    endpoint: endpoint,
                    path: path,
                    query: query,
                    proxyServer: proxyServer,
                    resolveAuthToken: resolveAuthToken
                )
            } catch {
                if error is CancellationError { throw error }
                lastError = error
            }
        }
        throw WorkshopError.download(lastError?.localizedDescription ?? "Steam CDN 请求失败")
    }

    private func requestBytes(
        server: CdnServer,
        endpoint: CdnRequestEndpoint,
        path: String,
        query: String?,
        proxyServer: CdnServer?,
        resolveAuthToken: (@Sendable (String) async throws -> String)?
    ) async throws -> Data {
        var currentQuery = query
        for attempt in 0 ..< 2 {
            let url = try buildURL(server: server, endpoint: endpoint, path: path, query: currentQuery, proxyServer: proxyServer)
            do {
                return try await http.get(url)
            } catch let HTTPError.status(code, _) where code == 403 && attempt == 0 && resolveAuthToken != nil {
                if let resolveAuthToken {
                    currentQuery = try await resolveAuthToken(server.host)
                }
            }
        }
        throw WorkshopError.download("Steam CDN 请求已重试仍失败")
    }

    public func buildURL(
        server: CdnServer,
        endpoint: CdnRequestEndpoint,
        path: String,
        query: String?,
        proxyServer: CdnServer?
    ) throws -> URL {
        let normalizedQuery = query?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "?", with: "", options: .anchored)
        let originPath = "/" + path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let originHost = server.vHost

        let useProxy = proxyServer?.useAsProxy == true && !(proxyServer?.proxyRequestPathTemplate ?? "").isEmpty
        let targetEndpoint = useProxy ? (proxyServer!.requestEndpoints.first ?? endpoint) : endpoint
        let sameEndpoint = targetEndpoint == endpoint
        let targetHost = sameEndpoint ? server.vHost : (proxyServer?.vHost ?? server.vHost)
        let targetPath: String
        if sameEndpoint {
            targetPath = originPath
        } else {
            let template = proxyServer?.proxyRequestPathTemplate ?? "%path%"
            var rewritten = template
                .replacingOccurrences(of: "%host%", with: originHost)
                .replacingOccurrences(of: "%path%", with: originPath)
            if !rewritten.hasPrefix("/") { rewritten = "/" + rewritten }
            targetPath = rewritten
        }

        var components = URLComponents()
        components.scheme = targetEndpoint.scheme
        components.host = targetHost
        components.port = targetEndpoint.port
        components.percentEncodedPath = targetPath
        if let normalizedQuery, !normalizedQuery.isEmpty {
            components.percentEncodedQuery = normalizedQuery
        }
        guard let url = components.url else {
            throw WorkshopError.download("无法构建 CDN 地址 host=\(targetHost) path=\(targetPath)")
        }
        return url
    }
}
