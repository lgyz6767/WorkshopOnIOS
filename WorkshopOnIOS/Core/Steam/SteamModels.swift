import Foundation

public struct CmServer: Hashable, Sendable {
    public let endpoint: String
    public let type: String
    public let dc: String

    public init(endpoint: String, type: String, dc: String = "") {
        self.endpoint = endpoint
        self.type = type
        self.dc = dc
    }

    public var webSocketURL: URL? {
        URL(string: "wss://\(endpoint)/cmsocket/")
    }
}

public struct CdnServer: Sendable, Hashable {
    public let type: String
    public let sourceId: Int32
    public let cellId: Int32
    public let load: Int32
    public let weightedLoad: Float
    public let numEntriesInClientList: Int32
    public let steamChinaOnly: Bool
    public let host: String
    public let vHost: String
    public let useAsProxy: Bool
    public let proxyRequestPathTemplate: String?
    public let httpsSupport: String
    public let allowedAppIds: [UInt32]
    public let priorityClass: UInt32

    public init(
        type: String,
        sourceId: Int32,
        cellId: Int32,
        load: Int32 = 0,
        weightedLoad: Float = 0,
        numEntriesInClientList: Int32 = 0,
        steamChinaOnly: Bool = false,
        host: String,
        vHost: String,
        useAsProxy: Bool = false,
        proxyRequestPathTemplate: String? = nil,
        httpsSupport: String = "",
        allowedAppIds: [UInt32] = [],
        priorityClass: UInt32 = 0
    ) {
        self.type = type
        self.sourceId = sourceId
        self.cellId = cellId
        self.load = load
        self.weightedLoad = weightedLoad
        self.numEntriesInClientList = numEntriesInClientList
        self.steamChinaOnly = steamChinaOnly
        self.host = host
        self.vHost = vHost
        self.useAsProxy = useAsProxy
        self.proxyRequestPathTemplate = proxyRequestPathTemplate
        self.httpsSupport = httpsSupport
        self.allowedAppIds = allowedAppIds
        self.priorityClass = priorityClass
    }

    private var normalizedHttpsSupport: String {
        httpsSupport.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    public var supportsHttps: Bool {
        normalizedHttpsSupport == "mandatory" || normalizedHttpsSupport == "optional"
    }

    public var requiresHttps: Bool { normalizedHttpsSupport == "mandatory" }

    public var requestEndpoints: [CdnRequestEndpoint] {
        var endpoints = [CdnRequestEndpoint(scheme: supportsHttps ? "https" : "http", port: supportsHttps ? 443 : 80)]
        if supportsHttps && !requiresHttps {
            endpoints.append(CdnRequestEndpoint(scheme: "http", port: 80))
        }
        return endpoints
    }
}

public struct CdnRequestEndpoint: Sendable, Hashable {
    public let scheme: String
    public let port: Int
}

public struct SessionContext: Sendable {
    public let sessionId: Int32
    public let steamId: UInt64
    public let cellId: UInt32
    public let heartbeatSeconds: Int
}

public struct CdnAuthToken: Sendable {
    public let token: String
    public let expiration: Date
}

public struct SteamAccountSession: Codable, Sendable {
    public let accountName: String
    public let steamId: UInt64
    public let refreshToken: String
    public let shouldRememberPassword: Bool
    public let machineName: String

    public init(
        accountName: String,
        steamId: UInt64,
        refreshToken: String,
        shouldRememberPassword: Bool = true,
        machineName: String = SteamDefaults.machineName
    ) {
        self.accountName = accountName
        self.steamId = steamId
        self.refreshToken = refreshToken
        self.shouldRememberPassword = shouldRememberPassword
        self.machineName = machineName
    }
}

public enum SteamDefaults {
    public static let machineName = "iOS Workshop"
    public static let websiteId = "Client"
    public static let clientOsType: Int32 = -500
    public static let protocolVersion: UInt32 = 65581

    // Steam universe 1 (public) / account type 10 (AnonUser)
    public static let anonymousSteamId: UInt64 = (1 << 56) | (10 << 52)
}

public enum SteamProtocolError: Error, LocalizedError, Sendable {
    case notConnected
    case transport(String)
    case timeout(String)
    case service(method: String, result: Int32, message: String?)
    case authentication(result: Int32, message: String)
    case protocolViolation(String)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .notConnected:
            return "Steam CM 会话尚未连接"
        case let .transport(detail):
            return "Steam 连接失败：\(detail)"
        case let .timeout(detail):
            return "Steam 请求超时：\(detail)"
        case let .service(method, result, message):
            var text = "Steam 服务请求失败：\(method) (EResult=\(result))"
            if let message, !message.isEmpty {
                text += "：\(message)"
            }
            return text
        case let .authentication(result, message):
            return "\(message) (EResult=\(result))"
        case let .protocolViolation(detail):
            return "Steam 协议异常：\(detail)"
        case .cancelled:
            return "任务已取消"
        }
    }

    public var resultCode: Int32? {
        switch self {
        case let .service(_, result, _): return result
        case let .authentication(result, _): return result
        default: return nil
        }
    }
}

public enum SteamResultDescription {
    public static func text(_ code: Int32) -> String? {
        switch code {
        case 5: return "账号名或密码错误"
        case 8: return "Steam 拒绝了当前认证请求参数"
        case 15: return "Steam 拒绝了这次认证请求"
        case 20: return "Steam 认证服务暂时不可用"
        case 63: return "需要邮箱中的 Steam Guard 验证码"
        case 65: return "Steam Guard 验证码错误"
        case 66: return "该账号当前无法使用邮箱验证码登录"
        case 74: return "需要先完成邮箱验证后才能登录"
        case 84: return "请求过于频繁，请稍后再试"
        case 85: return "需要 Steam 手机令牌确认或动态码"
        case 87: return "登录尝试过于频繁，请稍后再试"
        case 88: return "Steam 手机令牌动态码错误"
        default: return nil
        }
    }
}
