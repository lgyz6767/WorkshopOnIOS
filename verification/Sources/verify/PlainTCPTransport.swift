#if canImport(Glibc)
import Foundation
import Glibc
import WorkshopCore

/// Test-only transport: a plain TCP connection to `bridge.py`, which relays
/// binary frames to a real Steam CM over `wss://`. Used because
/// swift-corelibs-foundation cannot open WebSocket URLs.
final class PlainTCPTransport: CmTransport, @unchecked Sendable {
    let label: String
    private let fd: Int32
    private let lock = NSLock()
    private var closed = false

    init(host: String, port: Int32) throws {
        label = "\(host):\(port)"
        fd = socket(AF_INET, Int32(SOCK_STREAM.rawValue), 0)
        guard fd >= 0 else { throw TransportError.socket("socket() failed") }
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = UInt16(port).bigEndian
        addr.sin_addr = in_addr(s_addr: inet_addr(host))
        let result = withUnsafePointer(to: &addr) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPointer in
                Glibc.connect(fd, sockaddrPointer, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard result == 0 else {
            Glibc.close(fd)
            throw TransportError.socket("connect(\(label)) failed")
        }
    }

    static func bridgeFactory() -> CmTransportFactory {
        {
            _ in
            guard let raw = ProcessInfo.processInfo.environment["WOAD_BRIDGE"] else {
                throw TransportError.socket("未配置 WOAD_BRIDGE")
            }
            let parts = raw.split(separator: ":")
            guard parts.count == 2, let port = Int32(parts[1]) else {
                throw TransportError.socket("WOAD_BRIDGE 格式应为 host:port")
            }
            return try PlainTCPTransport(host: String(parts[0]), port: port)
        }
    }

    func send(_ data: Data) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            DispatchQueue.global().async {
                var frame = Data()
                var length = UInt32(data.count)
                withUnsafeBytes(of: &length) { frame.append(contentsOf: $0) }
                frame.append(data)
                let result = frame.withUnsafeBytes { raw -> Int in
                    guard let base = raw.baseAddress else { return 0 }
                    return Glibc.send(self.fd, base, frame.count, 0)
                }
                if result < 0 {
                    continuation.resume(throwing: TransportError.socket("send failed"))
                } else {
                    continuation.resume()
                }
            }
        }
    }

    func receive() async throws -> Data {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data, Error>) in
            DispatchQueue.global().async {
                var buffer = [UInt8](repeating: 0, count: 64 * 1024)
                let capacity = buffer.count
                let count = buffer.withUnsafeMutableBytes { raw -> Int in
                    guard let base = raw.baseAddress else { return 0 }
                    return Glibc.recv(self.fd, base, capacity, 0)
                }
                if count < 0 {
                    continuation.resume(throwing: TransportError.socket("recv failed"))
                } else if count == 0 {
                    continuation.resume(throwing: TransportError.socket("连接已关闭"))
                } else {
                    continuation.resume(returning: Data(buffer.prefix(count)))
                }
            }
        }
    }

    func close() {
        lock.lock()
        defer { lock.unlock() }
        guard !closed else { return }
        closed = true
        Glibc.close(fd)
    }
}

enum TransportError: Error, CustomStringConvertible {
    case socket(String)
    var description: String {
        switch self {
        case let .socket(message): return message
        }
    }
}
#endif
