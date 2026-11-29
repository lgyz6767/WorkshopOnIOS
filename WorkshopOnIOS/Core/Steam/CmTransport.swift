import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Byte-level transport used to talk to a Steam connection manager.
///
/// The shipping build uses a `URLSessionWebSocketTask` (see
/// `WebSocketTransport`). Tests on Linux inject a plain socket that is
/// bridged to the real CM by a helper script, because swift-corelibs-foundation
/// cannot open `wss://` URLs.
public protocol CmTransport: AnyObject, Sendable {
    var label: String { get }
    func send(_ data: Data) async throws
    func receive() async throws -> Data
    func close()
}

public typealias CmTransportFactory = @Sendable (CmServer) async throws -> CmTransport

/// WebSocket transport backed by URLSession (iOS / macOS).
public final class WebSocketTransport: CmTransport, @unchecked Sendable {
    public let label: String
    private let task: URLSessionWebSocketTask

    private init(task: URLSessionWebSocketTask, label: String) {
        self.task = task
        self.label = label
    }

    public static func factory(urlSession: URLSession, timeout: TimeInterval) -> CmTransportFactory {
        { server in
            try await WebSocketTransport.connect(server: server, urlSession: urlSession, timeout: timeout)
        }
    }

    public static func connect(
        server: CmServer,
        urlSession: URLSession,
        timeout: TimeInterval
    ) async throws -> WebSocketTransport {
        guard let url = server.webSocketURL else {
            throw SteamProtocolError.transport("非法 CM 地址：\(server.endpoint)")
        }
        let task = urlSession.webSocketTask(with: url)
        task.resume()
        let transport = WebSocketTransport(task: task, label: server.endpoint)
        do {
            try await withTimeout(seconds: timeout, label: "连接 \(server.endpoint)") {
                try await transport.ping()
            }
        } catch {
            transport.close()
            throw error
        }
        return transport
    }

    private func ping() async throws {
        let task = self.task
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            task.sendPing { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }

    public func send(_ data: Data) async throws {
        try await task.send(.data(data))
    }

    public func receive() async throws -> Data {
        let message = try await task.receive()
        switch message {
        case let .data(payload):
            return payload
        case let .string(text):
            return Data(text.utf8)
        @unknown default:
            throw SteamProtocolError.transport("未知的 WebSocket 消息类型")
        }
    }

    public func close() {
        task.cancel(with: .goingAway, reason: nil)
    }
}
