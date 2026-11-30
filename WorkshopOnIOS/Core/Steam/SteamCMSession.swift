import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A Steam CM websocket session: transport, anonymous/refresh-token logon,
/// service method calls and depot key requests.
public actor SteamCMSession {
    public typealias LogHandler = @Sendable (String) -> Void

    private struct Pending {
        let method: String
        let expectedEmsg: Int32
        let continuation: CheckedContinuation<ProtoMessage, Error>
        let watchdog: Task<Void, Never>
    }

    private struct Selected {
        let transport: CmTransport
        let server: CmServer
    }

    private let transportFactory: CmTransportFactory
    private let machineId: Data
    private let machineName: String
    private let connectionTimeout: TimeInterval
    private let logonTimeout: TimeInterval
    private let stagger: TimeInterval
    private let logger: LogHandler

    private var socket: CmTransport?
    private var currentServer: CmServer?
    private var receiveTask: Task<Void, Never>?
    private var heartbeatTask: Task<Void, Never>?
    private var pending: [UInt64: Pending] = [:]
    private var nextJobId: UInt64 = 1
    private var logonContinuation: CheckedContinuation<SessionContext, Error>?
    private var logonWatchdog: Task<Void, Never>?
    private var closed = false

    public private(set) var session: SessionContext?

    /// 只有当 socket 与登录上下文同时存在时才认为会话可用。
    /// 半开连接（服务端已断开但本地还没收到 close）也算不可用。

    public init(
        urlSession: URLSession = .shared,
        transportFactory: CmTransportFactory? = nil,
        machineId: Data = SteamMachineID.defaultValue(),
        machineName: String = SteamDefaults.machineName,
        connectionTimeout: TimeInterval = 10,
        logonTimeout: TimeInterval = 15,
        stagger: TimeInterval = 0.25,
        logger: @escaping LogHandler = { _ in }
    ) {
        self.transportFactory = transportFactory
            ?? WebSocketTransport.factory(urlSession: urlSession, timeout: connectionTimeout)
        self.machineId = machineId
        self.machineName = machineName
        self.connectionTimeout = connectionTimeout
        self.logonTimeout = logonTimeout
        self.stagger = stagger
        self.logger = logger
    }

    // MARK: - Transport

    /// Opens a websocket without logging on. Used by the credential auth flow.
    public func connectTransport(_ servers: [CmServer]) async throws {
        if socket != nil { return }
        guard !servers.isEmpty else {
            throw SteamProtocolError.transport("没有可用的 Steam CM 服务器")
        }
        let candidates = Array(servers.prefix(10))
        let selected = try await raceConnections(candidates)
        socket = selected.transport
        currentServer = selected.server
        closed = false
        logger("Steam CM connected: \(selected.server.endpoint)")
        startReceiveLoop(selected.transport)
        try await send(SteamPacketCodec.encode(
            emsg: SteamEMsg.clientHello,
            header: ProtoWriter(),
            body: SteamMessages.clientHello()
        ))
    }

    private func raceConnections(_ candidates: [CmServer]) async throws -> Selected {
        let timeout = connectionTimeout
        let staggerValue = stagger
        return try await withThrowingTaskGroup(of: Result<Selected, Error>.self) { group -> Selected in
            for (index, server) in candidates.enumerated() {
                group.addTask { [weak self] in
                    guard let self else {
                        return .failure(SteamProtocolError.transport("会话已释放"))
                    }
                    do {
                        if index > 0 {
                            try await Task.sleep(nanoseconds: UInt64(Double(index) * staggerValue * 1_000_000_000))
                        }
                        let factory = self.transportFactory
                        let transport = try await withTimeout(seconds: timeout, label: "连接 \(server.endpoint)") {
                            try await factory(server)
                        }
                        return .success(Selected(transport: transport, server: server))
                    } catch {
                        return .failure(error)
                    }
                }
            }

            var lastError: Error = SteamProtocolError.transport("无法连接任何 Steam CM 节点")
            for try await result in group {
                switch result {
                case let .success(selected):
                    group.cancelAll()
                    return selected
                case let .failure(error):
                    lastError = error
                }
            }
            throw lastError
        }
    }

    private func startReceiveLoop(_ transport: CmTransport) {
        receiveTask?.cancel()
        receiveTask = Task { [weak self] in
            while true {
                do {
                    let data = try await transport.receive()
                    await self?.handleIncoming(data)
                } catch {
                    await self?.handleTransportFailure(error)
                    return
                }
            }
        }
    }

    // MARK: - Logon

    @discardableResult
    public func logonAnonymous(_ servers: [CmServer]) async throws -> SessionContext {
        if let session { return session }
        try await connectTransport(servers)
        let ip = SteamMachineID.obfuscatedPrivateIPv4()
        let body = SteamMessages.logonAnonymous(machineId: machineId, machineName: machineName, ipV4: ip)
        return try await performLogon(body: body, steamId: SteamDefaults.anonymousSteamId, label: "匿名")
    }

    @discardableResult
    public func logon(_ servers: [CmServer], account: SteamAccountSession) async throws -> SessionContext {
        if let session { return session }
        try await connectTransport(servers)
        let ip = SteamMachineID.obfuscatedPrivateIPv4()
        let body = SteamMessages.logon(account: account, machineId: machineId, ipV4: ip)
        return try await performLogon(body: body, steamId: account.steamId, label: account.accountName)
    }

    private func performLogon(body: Data, steamId: UInt64, label: String) async throws -> SessionContext {
        let packet = SteamPacketCodec.encode(
            emsg: SteamEMsg.clientLogon,
            header: SteamMessages.header(sessionId: 0, steamId: steamId),
            body: body
        )
        let activeSocket = socket
        let timeout = logonTimeout

        let result: SessionContext = try await withCheckedThrowingContinuation { continuation in
            logonContinuation = continuation
            logonWatchdog?.cancel()
            logonWatchdog = Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                await self?.failLogon(SteamProtocolError.timeout("登录 \(label)"))
            }
            Task { [weak self, activeSocket, packet] in
                guard let activeSocket else {
                    await self?.failLogon(SteamProtocolError.notConnected)
                    return
                }
                do {
                    if ProcessInfo.processInfo.environment["WOAD_DEBUG"] != nil {
                        let hex = packet.prefix(96).map { String(format: "%02x", $0) }.joined()
                        await self?.logger("→ logon \(packet.count) bytes hex=\(hex)")
                    }
                    try await activeSocket.send(packet)
                } catch {
                    await self?.failLogon(SteamProtocolError.transport(error.localizedDescription))
                }
            }
        }
        logger("Steam CM logged on as \(label), cell=\(result.cellId)")
        startHeartbeat(interval: result.heartbeatSeconds)
        return result
    }

    private func startHeartbeat(interval: Int) {
        heartbeatTask?.cancel()
        let seconds = max(interval, 10)
        heartbeatTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(seconds) * 1_000_000_000)
                guard let self else { return }
                await self.sendHeartbeat()
            }
        }
    }

    private func sendHeartbeat() {
        guard let socket, let session else { return }
        let packet = SteamPacketCodec.encode(
            emsg: SteamEMsg.clientHeartBeat,
            header: SteamMessages.header(sessionId: session.sessionId, steamId: session.steamId),
            body: Data()
        )
        Task { [socket] in try? await socket.send(packet) }
    }

    // MARK: - Service calls

    public func callService(
        method: String,
        request: Data,
        timeout: TimeInterval = 20
    ) async throws -> ProtoMessage {
        guard let socket else { throw SteamProtocolError.notConnected }
        let jobId = nextJobId
        nextJobId += 1

        let emsg: Int32 = session == nil
            ? SteamEMsg.serviceMethodCallFromClientNonAuthed
            : SteamEMsg.serviceMethodCallFromClient
        let header = SteamMessages.header(
            sessionId: session?.sessionId,
            steamId: session?.steamId,
            jobIdSource: jobId,
            targetJobName: method
        )
        let packet = SteamPacketCodec.encode(emsg: emsg, header: header, body: request)
        let activeSocket = socket

        let response: ProtoMessage = try await withCheckedThrowingContinuation { continuation in
            let watchdog = Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                await self?.failPending(jobId, error: SteamProtocolError.timeout(method))
            }
            pending[jobId] = Pending(
                method: method,
                expectedEmsg: SteamEMsg.serviceMethodResponse,
                continuation: continuation,
                watchdog: watchdog
            )
            Task { [weak self, activeSocket, packet] in
                do {
                    try await activeSocket.send(packet)
                } catch {
                    await self?.failPending(jobId, error: SteamProtocolError.transport(error.localizedDescription))
                }
            }
        }

        if response.has(13), response.int32(13) != 1 {
            throw SteamProtocolError.service(
                method: method,
                result: response.int32(13),
                message: response.has(14) ? response.string(14) : nil
            )
        }
        return response
    }

    public func requestDepotDecryptionKey(appId: UInt32, depotId: UInt32, timeout: TimeInterval = 20) async throws -> Data {
        guard let socket, let session else { throw SteamProtocolError.notConnected }
        let jobId = nextJobId
        nextJobId += 1
        let packet = SteamPacketCodec.encode(
            emsg: SteamEMsg.clientGetDepotDecryptionKey,
            header: SteamMessages.header(sessionId: session.sessionId, steamId: session.steamId, jobIdSource: jobId),
            body: SteamMessages.depotDecryptionKey(appId: appId, depotId: depotId)
        )
        let activeSocket = socket

        let response: ProtoMessage = try await withCheckedThrowingContinuation { continuation in
            let watchdog = Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                await self?.failPending(jobId, error: SteamProtocolError.timeout("获取 Depot Key"))
            }
            pending[jobId] = Pending(
                method: "ClientGetDepotDecryptionKey",
                expectedEmsg: SteamEMsg.clientGetDepotDecryptionKeyResponse,
                continuation: continuation,
                watchdog: watchdog
            )
            Task { [weak self, activeSocket, packet] in
                do {
                    try await activeSocket.send(packet)
                } catch {
                    await self?.failPending(jobId, error: SteamProtocolError.transport(error.localizedDescription))
                }
            }
        }

        let result = response.int32(1)
        guard result == 1 else {
            throw SteamProtocolError.service(method: "ClientGetDepotDecryptionKey", result: result, message: nil)
        }
        let key = response.data(3)
        guard !key.isEmpty else {
            throw SteamProtocolError.protocolViolation("Steam 返回了空的 Depot Key")
        }
        return key
    }

    /// 丢弃当前连接与登录状态，供上层在超时后重建。
    public func reset() {
        receiveTask?.cancel()
        receiveTask = nil
        heartbeatTask?.cancel()
        heartbeatTask = nil
        for (_, request) in pending {
            request.watchdog.cancel()
            request.continuation.resume(throwing: SteamProtocolError.transport("会话已重建"))
        }
        pending.removeAll()
        failLogon(SteamProtocolError.transport("会话已重建"))
        socket?.close()
        socket = nil
        session = nil
        currentServer = nil
    }

    // MARK: - Incoming packets

    private func handleIncoming(_ raw: Data) {
        guard raw.count >= 8, let packet = try? SteamPacketCodec.decode(raw) else {
            if ProcessInfo.processInfo.environment["WOAD_DEBUG"] != nil {
                logger("← 无法解析的帧 \(raw.count) bytes")
            }
            return
        }
        if ProcessInfo.processInfo.environment["WOAD_DEBUG"] != nil {
            logger("← emsg=\(packet.emsg) len=\(raw.count)")
        }

        if packet.emsg == SteamEMsg.multi {
            if let nested = try? SteamPacketCodec.expandMulti(body: packet.body) {
                nested.forEach { handleIncoming($0) }
            }
            return
        }

        let targetJobId = packet.header.uint64(11)
        if targetJobId != 0, targetJobId != UInt64.max,
           let pendingRequest = pending[targetJobId],
           pendingRequest.expectedEmsg == packet.emsg {
            pending[targetJobId] = nil
            pendingRequest.watchdog.cancel()
            let body = (try? ProtoMessage(packet.body)) ?? ProtoMessage()
            pendingRequest.continuation.resume(returning: body)
            return
        }

        switch packet.emsg {
        case SteamEMsg.clientLogOnResponse:
            handleLogonResponse(packet)
        case SteamEMsg.clientLoggedOff:
            let result = (try? ProtoMessage(packet.body))?.int32(1) ?? 0
            handleTransportFailure(SteamProtocolError.protocolViolation("Steam 服务端已断开登录 (EResult=\(result))"))
        default:
            break
        }
    }

    private func handleLogonResponse(_ packet: SteamPacket) {
        let response = (try? ProtoMessage(packet.body)) ?? ProtoMessage()
        let result = response.int32(1, default: 2)
        guard result == 1 else {
            let detail = SteamResultDescription.text(result) ?? "Steam 会话登录失败"
            failLogon(SteamProtocolError.authentication(result: result, message: detail))
            return
        }
        let heartbeat = response.int32(2) > 0 ? response.int32(2) : response.int32(3)
        let context = SessionContext(
            sessionId: packet.header.int32(2),
            steamId: packet.header.uint64(1),
            cellId: response.uint32(7),
            heartbeatSeconds: Int(heartbeat > 0 ? heartbeat : 30)
        )
        session = context
        heartbeatTask?.cancel()
        let continuation = logonContinuation
        logonContinuation = nil
        logonWatchdog?.cancel()
        logonWatchdog = nil
        continuation?.resume(returning: context)
    }

    private func failLogon(_ error: Error) {
        let continuation = logonContinuation
        logonContinuation = nil
        logonWatchdog?.cancel()
        logonWatchdog = nil
        continuation?.resume(throwing: error)
    }

    private func failPending(_ jobId: UInt64, error: Error) {
        guard let request = pending[jobId] else { return }
        pending[jobId] = nil
        request.watchdog.cancel()
        request.continuation.resume(throwing: error)
    }

    private func handleTransportFailure(_ error: Error) {
        guard !closed else { return }
        session = nil
        currentServer = nil
        heartbeatTask?.cancel()
        heartbeatTask = nil
        let requests = pending
        pending.removeAll()
        for (_, request) in requests {
            request.watchdog.cancel()
            request.continuation.resume(throwing: error)
        }
        failLogon(error)
        socket?.close()
        socket = nil
        logger("Steam CM transport closed: \(error.localizedDescription)")
    }

    private func send(_ packet: Data) async throws {
        guard let socket else { throw SteamProtocolError.notConnected }
        if ProcessInfo.processInfo.environment["WOAD_DEBUG"] != nil {
            let emsg = packet.count >= 4 ? Int32(bitPattern: UInt32(packet[packet.startIndex])
                | UInt32(packet[packet.index(packet.startIndex, offsetBy: 1)]) << 8
                | UInt32(packet[packet.index(packet.startIndex, offsetBy: 2)]) << 16
                | UInt32(packet[packet.index(packet.startIndex, offsetBy: 3)]) << 24) : -1
            logger("→ emsg=\(emsg) len=\(packet.count) hex=\(packet.prefix(48).map { String(format: "%02x", $0) }.joined())")
        }
        try await socket.send(packet)
    }

    public func close() {
        closed = true
        receiveTask?.cancel()
        receiveTask = nil
        heartbeatTask?.cancel()
        heartbeatTask = nil
        handleTransportFailure(SteamProtocolError.transport("会话已关闭"))
    }

    public var isLoggedOn: Bool { session != nil && socket != nil }
}

/// Races an operation against a timeout.
func withTimeout<T>(
    seconds: TimeInterval,
    label: String,
    operation: @escaping @Sendable () async throws -> T
) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask { try await operation() }
        group.addTask {
            try await Task.sleep(nanoseconds: UInt64(max(seconds, 0.1) * 1_000_000_000))
            throw SteamProtocolError.timeout(label)
        }
        guard let result = try await group.next() else {
            throw SteamProtocolError.timeout(label)
        }
        group.cancelAll()
        return result
    }
}
