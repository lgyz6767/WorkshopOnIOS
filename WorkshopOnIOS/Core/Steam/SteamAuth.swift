import Foundation

public enum SteamGuardType: Int32, Codable, Sendable {
    case unknown = 0
    case none = 1
    case emailCode = 2
    case deviceCode = 3
    case deviceConfirmation = 4
    case emailConfirmation = 5
    case machineToken = 6
    case legacyMachineAuth = 7

    public var displayText: String {
        switch self {
        case .none: return "无需验证"
        case .emailCode: return "邮箱验证码"
        case .deviceCode: return "手机令牌动态码"
        case .deviceConfirmation: return "手机 Steam App 确认"
        case .emailConfirmation: return "邮箱确认链接"
        case .machineToken, .legacyMachineAuth: return "本机令牌"
        case .unknown: return "未知验证方式"
        }
    }

    public var requiresCodeEntry: Bool {
        self == .emailCode || self == .deviceCode
    }
}

public struct SteamGuardChallenge: Sendable {
    public let type: SteamGuardType
    public let message: String?
}

public struct SteamAuthResult: Sendable {
    public let steamId: UInt64
    public let accountName: String
    public let refreshToken: String
    public let accessToken: String
    public let newGuardData: String?
}

public struct SteamWebTokens: Sendable {
    public let accessToken: String
    public let refreshToken: String?
}

public final class SteamAuthFlow {
    public let steamId: UInt64
    public let clientId: UInt64
    public let pollingInterval: TimeInterval
    public let challenges: [SteamGuardChallenge]

    private let session: SteamCMSession
    private let requestId: Data
    private let logger: (String) -> Void

    init(
        session: SteamCMSession,
        steamId: UInt64,
        clientId: UInt64,
        requestId: Data,
        pollingInterval: TimeInterval,
        challenges: [SteamGuardChallenge],
        logger: @escaping (String) -> Void
    ) {
        self.session = session
        self.steamId = steamId
        self.clientId = clientId
        self.requestId = requestId
        self.pollingInterval = pollingInterval
        self.challenges = challenges
        self.logger = logger
    }

    public func submitGuardCode(_ type: SteamGuardType, code: String) async throws {
        let body = SteamMessages.updateAuthSessionWithSteamGuardCode(
            clientId: clientId,
            steamId: steamId,
            code: code,
            codeType: type.rawValue
        )
        _ = try await session.callService(
            method: "Authentication.UpdateAuthSessionWithSteamGuardCode#1",
            request: body
        )
        logger("Steam Guard 验证码已提交")
    }

    public func poll() async throws -> SteamAuthResult? {
        let body = SteamMessages.pollAuthSessionStatus(clientId: clientId, requestId: requestId)
        let response = try await session.callService(
            method: "Authentication.PollAuthSessionStatus#1",
            request: body
        )
        let refreshToken = response.string(3)
        guard !refreshToken.isEmpty else { return nil }
        return SteamAuthResult(
            steamId: steamId,
            accountName: response.string(6),
            refreshToken: refreshToken,
            accessToken: response.string(4),
            newGuardData: response.string(7).nonEmpty
        )
    }

    public func awaitResult(maxAttempts: Int = 120) async throws -> SteamAuthResult {
        for attempt in 1 ... maxAttempts {
            if let result = try await poll() {
                logger("Steam 登录成功：\(result.accountName)（第 \(attempt) 次轮询）")
                close()
                return result
            }
            try await Task.sleep(nanoseconds: UInt64(max(pollingInterval, 1) * 1_000_000_000))
        }
        throw SteamProtocolError.timeout("等待 Steam 登录确认")
    }

    public func close() {
        Task { await session.close() }
    }
}

public final class SteamAuthClient {
    private let directory: SteamDirectoryClient
    private let logger: (String) -> Void

    public init(directory: SteamDirectoryClient = SteamDirectoryClient(), logger: @escaping (String) -> Void = { _ in }) {
        self.directory = directory
        self.logger = logger
    }

    /// Starts a credential login. The returned flow must be polled to finish.
    public func beginLogin(username: String, password: String, guardData: String?) async throws -> SteamAuthFlow {
        let servers = try await directory.loadCMServers()
        let session = SteamCMSession(logger: { [logger] in logger($0) })
        do {
            try await session.connectTransport(servers)
            let rsaResponse = try await session.callService(
                method: "Authentication.GetPasswordRSAPublicKey#1",
                request: SteamMessages.getPasswordRSAPublicKey(accountName: username)
            )
            let modulus = rsaResponse.string(1)
            let exponent = rsaResponse.string(2)
            guard !modulus.isEmpty, !exponent.isEmpty else {
                throw SteamProtocolError.protocolViolation("Steam 未返回 RSA 公钥")
            }
            let encryptedPassword = try PlatformCrypto.rsaEncryptPKCS1(
                plaintext: Data(password.utf8),
                modulusHex: modulus,
                exponentHex: exponent
            )
            let encryptedBase64 = encryptedPassword.base64EncodedString()

            let request = SteamMessages.beginAuthSessionViaCredentials(
                accountName: username,
                encryptedPassword: encryptedBase64,
                encryptionTimestamp: rsaResponse.uint64(3),
                websiteId: SteamDefaults.websiteId,
                persistence: 1,
                device: SteamMessages.DeviceDetails(
                    friendlyName: "iPhone (\(SteamDefaults.machineName))",
                    machineId: SteamMachineID.defaultValue()
                ),
                guardData: guardData
            )
            let response = try await session.callService(
                method: "Authentication.BeginAuthSessionViaCredentials#1",
                request: request
            )

            let challenges = response.repeatedMessages(4).map { message in
                SteamGuardChallenge(
                    type: SteamGuardType(rawValue: message.int32(1)) ?? .unknown,
                    message: message.string(2).nonEmpty
                )
            }.sorted { $0.sortOrder < $1.sortOrder }

            logger("认证会话已建立，验证方式：\(challenges.map(\.type.displayText).joined(separator: ","))")

            return SteamAuthFlow(
                session: session,
                steamId: response.uint64(5),
                clientId: response.uint64(1),
                requestId: response.data(2),
                pollingInterval: TimeInterval(max(response.float(3), 1)),
                challenges: challenges,
                logger: logger
            )
        } catch {
            await session.close()
            throw Self.wrap(error, prefix: "Steam 登录失败")
        }
    }

    public func generateAccessToken(account: SteamAccountSession, allowRenewal: Bool) async throws -> SteamWebTokens {
        let servers = try await directory.loadCMServers()
        let session = SteamCMSession(logger: { [logger] in logger($0) })
        defer { Task { await session.close() } }
        try await session.logon(servers, account: account)
        let response = try await session.callService(
            method: "Authentication.GenerateAccessTokenForApp#1",
            request: SteamMessages.generateAccessTokenForApp(account: account, allowRenewal: allowRenewal)
        )
        return SteamWebTokens(
            accessToken: response.string(1),
            refreshToken: response.string(2).nonEmpty
        )
    }

    public static func wrap(_ error: Error, prefix: String) -> Error {
        if let error = error as? SteamProtocolError { return error }
        if let error = error as? HTTPError { return SteamProtocolError.transport(error.localizedDescription) }
        return SteamProtocolError.transport("\(prefix)：\(error.localizedDescription)")
    }
}

private extension SteamGuardChallenge {
    var sortOrder: Int {
        switch type {
        case .none: return 0
        case .deviceConfirmation: return 1
        case .deviceCode: return 2
        case .emailCode: return 3
        case .emailConfirmation: return 4
        case .machineToken: return 5
        case .legacyMachineAuth: return 6
        case .unknown: return 7
        }
    }
}

extension String {
    var nonEmpty: String? {
        isEmpty ? nil : self
    }
}
