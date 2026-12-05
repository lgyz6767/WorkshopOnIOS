import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum HTTPError: Error, LocalizedError, Sendable {
    case status(Int, String)
    case transport(String)
    case decoding(String)

    public var errorDescription: String? {
        switch self {
        case let .status(code, url):
            return "HTTP \(code)：\(url)"
        case let .transport(detail):
            return "网络错误：\(detail)"
        case let .decoding(detail):
            return "数据解析失败：\(detail)"
        }
    }
}

/// Small async HTTP helper shared by the Steam web endpoints.
public final class HTTPClient: @unchecked Sendable {
    public static let steamUserAgent =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 15_8 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/15.6 Mobile/15E148 Safari/604.1"

    public let session: URLSession
    private let cookieStorage: HTTPCookieStorage

    public init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.default
            configuration.timeoutIntervalForRequest = 15
            configuration.timeoutIntervalForResource = 120
            configuration.httpAdditionalHeaders = [
                "User-Agent": HTTPClient.steamUserAgent,
                "Accept-Language": "zh-CN,zh;q=0.9,en;q=0.8",
            ]
            self.session = URLSession(configuration: configuration)
        }
        self.cookieStorage = HTTPCookieStorage.shared
    }

    public func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw HTTPError.transport("非 HTTP 响应")
            }
            guard (200 ..< 300).contains(http.statusCode) else {
                throw HTTPError.status(http.statusCode, request.url?.absoluteString ?? "")
            }
            return (data, http)
        } catch let error as HTTPError {
            throw error
        } catch {
            throw HTTPError.transport(error.localizedDescription)
        }
    }

    public func get(_ url: URL, headers: [String: String] = [:]) async throws -> Data {
        var request = URLRequest(url: url)
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }
        return try await data(for: request).0
    }

    public func postForm(_ url: URL, fields: [(String, String)], headers: [String: String] = [:]) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }
        request.httpBody = HTTPClient.formEncode(fields)
        return try await data(for: request).0
    }

    public static func formEncode(_ fields: [(String, String)]) -> Data {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        let body = fields.map { key, value in
            let encodedKey = key.addingPercentEncoding(withAllowedCharacters: allowed) ?? key
            let encodedValue = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
            return "\(encodedKey)=\(encodedValue)"
        }.joined(separator: "&")
        return Data(body.utf8)
    }

    public func setCookie(_ cookie: HTTPCookie) {
        cookieStorage.setCookie(cookie)
    }

    public func cookies(for url: URL) -> [HTTPCookie] {
        cookieStorage.cookies(for: url) ?? []
    }
}

public final class SteamDirectoryClient: @unchecked Sendable {
    private let http: HTTPClient
    private let apiBase = URL(string: "https://api.steampowered.com/")!
    private let lock = NSLock()
    private var cachedCMServers: [CmServer]?
    private var cachedAt: Date = .distantPast

    public init(http: HTTPClient = HTTPClient()) {
        self.http = http
    }

    public func loadCMServers(cellId: UInt32 = 0, maxCount: UInt32 = 50) async throws -> [CmServer] {
        if let raw = ProcessInfo.processInfo.environment["WOAD_CM_LIST"], !raw.isEmpty {
            let parsed = raw.split(separator: ",").compactMap { entry -> CmServer? in
                entry.contains(":") ? CmServer(endpoint: String(entry), type: "websockets", dc: "") : nil
            }
            if !parsed.isEmpty { return parsed }
        }
        guard var components = URLComponents(url: apiBase.appendingPathComponent("ISteamDirectory/GetCMListForConnect/v1/"), resolvingAgainstBaseURL: false) else {
            throw HTTPError.transport("非法目录地址")
        }
        components.queryItems = [
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "cellid", value: String(cellId)),
            URLQueryItem(name: "maxcount", value: String(maxCount)),
        ]
        guard let url = components.url else { throw HTTPError.transport("非法目录地址") }

        // 目录接口在国内容易被墙，而且每次进页面都等它 15 秒会让首屏一直转圈。
        // 先在内存里缓存最近一次结果，并给网络请求一个 6 秒的硬上限，超时直接用内置节点池。
        let (cached, cacheAge) = readServerCache()
        if let cached, !cached.isEmpty, cacheAge < 600 {
            return cached
        }

        let payload: Data
        do {
            payload = try await withTimeout(seconds: 6, label: "CM 节点目录") {
                try await self.http.get(url)
            }
        } catch {
            // api.steampowered.com is frequently unreachable from mainland
            // networks; fall back to the built-in edge pool instead of failing.
            let fallback = Self.fallbackCMServers()
            if !fallback.isEmpty { return fallback }
            throw error
        }
        do {
            let envelope = try JSONDecoder().decode(CMListEnvelope.self, from: payload)
            var seen = Set<String>()
            let servers = envelope.response.serverlist
                .filter { $0.type == "websockets" }
                .filter { seen.insert($0.endpoint).inserted }

            // Interleave regions so one blocked region cannot fill the whole
            // candidate window with unreachable hosts.
            var grouped: [String: [CMServerDTO]] = [:]
            var order: [String] = []
            for server in servers {
                let key = (server.dc ?? "").isEmpty ? String(server.endpoint.split(separator: ":").first ?? "") : server.dc!
                if grouped[key] == nil {
                    grouped[key] = []
                    order.append(key)
                }
                grouped[key]?.append(server)
            }
            var result: [CmServer] = []
            var index = 0
            while true {
                var appended = false
                for key in order {
                    if let list = grouped[key], index < list.count {
                        let item = list[index]
                        result.append(CmServer(endpoint: item.endpoint, type: item.type, dc: item.dc ?? ""))
                        appended = true
                    }
                }
                if !appended { break }
                index += 1
            }
            if !result.isEmpty { storeServerCache(result) }
            return result
        } catch {
            throw HTTPError.decoding(error.localizedDescription)
        }
    }

    /// Hard-coded Steam connection manager pool used when the directory
    /// service cannot be reached (common on mainland China networks).
    public static func fallbackCMServers() -> [CmServer] {
        if let raw = ProcessInfo.processInfo.environment["WOAD_CM_LIST"], !raw.isEmpty {
            let parsed = raw.split(separator: ",").compactMap { entry -> CmServer? in
                let host = String(entry)
                guard host.contains(":") else { return nil }
                return CmServer(endpoint: host, type: "websockets", dc: "")
            }
            if !parsed.isEmpty { return parsed }
        }
        let seeds = [
            "cmp1-hkg1.steamserver.net:27021",
            "cmp2-hkg1.steamserver.net:27021",
            "cmp1-hkg1.steamserver.net:27019",
            "cmp2-hkg1.steamserver.net:27019",
            "cmp1-sgp1.steamserver.net:27019",
            "cmp2-sgp1.steamserver.net:27018",
            "cmp1-tyo3.steamserver.net:27018",
            "cmp1-lax1.steamserver.net:27018",
        ]
        return seeds.map { CmServer(endpoint: $0, type: "websockets", dc: "") }
    }

    private func readServerCache() -> ([CmServer]?, TimeInterval) {
        lock.lock()
        defer { lock.unlock() }
        return (cachedCMServers, Date().timeIntervalSince(cachedAt))
    }

    private func storeServerCache(_ servers: [CmServer]) {
        lock.lock()
        cachedCMServers = servers
        cachedAt = Date()
        lock.unlock()
    }

    public func loadContentServers(cellId: UInt32 = 0, maxCount: UInt32 = 20) async throws -> [CdnServer] {
        guard var components = URLComponents(url: apiBase.appendingPathComponent("IContentServerDirectoryService/GetServersForSteamPipe/v1/"), resolvingAgainstBaseURL: false) else {
            throw HTTPError.transport("非法内容服务器地址")
        }
        components.queryItems = [
            URLQueryItem(name: "cell_id", value: String(cellId)),
            URLQueryItem(name: "max_servers", value: String(maxCount)),
        ]
        guard let url = components.url else { throw HTTPError.transport("非法内容服务器地址") }
        let payload = try await http.get(url)
        do {
            let envelope = try JSONDecoder().decode(ContentServerEnvelope.self, from: payload)
            return envelope.response.servers.map { server in
                CdnServer(
                    type: server.type,
                    sourceId: server.sourceId ?? 0,
                    cellId: server.cellId ?? Int32(cellId),
                    load: server.load ?? 0,
                    weightedLoad: server.weightedLoad ?? 0,
                    numEntriesInClientList: server.numEntriesInClientList ?? 0,
                    steamChinaOnly: server.steamChinaOnly ?? false,
                    host: server.host,
                    vHost: server.vhost,
                    useAsProxy: server.useAsProxy ?? false,
                    proxyRequestPathTemplate: server.proxyRequestPathTemplate,
                    httpsSupport: server.httpsSupport ?? "",
                    allowedAppIds: (server.allowedAppIds ?? []).map { UInt32(truncatingIfNeeded: $0) },
                    priorityClass: UInt32(truncatingIfNeeded: server.priorityClass ?? 0)
                )
            }
        } catch {
            throw HTTPError.decoding(error.localizedDescription)
        }
    }
}

private struct CMListEnvelope: Decodable {
    struct Response: Decodable {
        let serverlist: [CMServerDTO]
    }
    let response: Response
}

private struct CMServerDTO: Decodable {
    let endpoint: String
    let type: String
    let dc: String?
}

private struct ContentServerEnvelope: Decodable {
    struct Response: Decodable {
        let servers: [CDNServerDTO]
    }
    let response: Response
}

private struct CDNServerDTO: Decodable {
    let type: String
    let sourceId: Int32?
    let cellId: Int32?
    let load: Int32?
    let weightedLoad: Float?
    let numEntriesInClientList: Int32?
    let steamChinaOnly: Bool?
    let host: String
    let vhost: String
    let useAsProxy: Bool?
    let proxyRequestPathTemplate: String?
    let httpsSupport: String?
    let allowedAppIds: [Int32]?
    let priorityClass: Int32?

    enum CodingKeys: String, CodingKey {
        case type
        case sourceId = "source_id"
        case cellId = "cell_id"
        case load
        case weightedLoad = "weighted_load"
        case numEntriesInClientList = "num_entries_in_client_list"
        case steamChinaOnly = "steam_china_only"
        case host
        case vhost
        case useAsProxy = "use_as_proxy"
        case proxyRequestPathTemplate = "proxy_request_path_template"
        case httpsSupport = "https_support"
        case allowedAppIds = "allowed_app_ids"
        case priorityClass = "priority_class"
    }
}
