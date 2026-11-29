import Foundation
#if canImport(CShims)
#if canImport(CShims)
import CShims
#endif
#endif

public enum SteamEMsg {
    public static let multi: Int32 = 1
    public static let serviceMethod: Int32 = 146
    public static let serviceMethodResponse: Int32 = 147
    public static let serviceMethodCallFromClient: Int32 = 151
    public static let clientHeartBeat: Int32 = 703
    public static let clientLogOnResponse: Int32 = 751
    public static let clientLoggedOff: Int32 = 757
    public static let clientGetDepotDecryptionKey: Int32 = 5438
    public static let clientGetDepotDecryptionKeyResponse: Int32 = 5439
    public static let serviceMethodCallFromClientNonAuthed: Int32 = 9804
    public static let clientHello: Int32 = 9805
    public static let clientLogon: Int32 = 5514
}

public struct SteamPacket: Sendable {
    public let emsg: Int32
    public let header: ProtoMessage
    public let body: Data
}

public enum SteamPacketCodec {
    public static let protoMask: Int32 = Int32.min

    public static func makeMessageId(_ emsg: Int32, protobuf: Bool = true) -> Int32 {
        protobuf ? (emsg | protoMask) : emsg
    }

    public static func baseMessageId(_ raw: Int32) -> Int32 {
        raw & Int32.max
    }

    public static func isProtobuf(_ raw: Int32) -> Bool {
        (raw & protoMask) != 0
    }

    public static func encode(emsg: Int32, header: ProtoWriter, body: Data) -> Data {
        let headerData = header.data
        var data = Data()
        data.reserveCapacity(8 + headerData.count + body.count)
        data.appendLittleEndian(Int32(makeMessageId(emsg)))
        data.appendLittleEndian(Int32(headerData.count))
        data.append(headerData)
        data.append(body)
        return data
    }

    public static func decode(_ raw: Data) throws -> SteamPacket {
        guard raw.count >= 8 else {
            throw SteamProtocolError.protocolViolation("Steam 数据包过短（\(raw.count) 字节）")
        }
        let messageId = raw.readLittleEndianInt32(at: 0)
        guard isProtobuf(messageId) else {
            throw SteamProtocolError.protocolViolation("不支持非 protobuf 数据包")
        }
        let headerLength = Int(raw.readLittleEndianInt32(at: 4))
        guard headerLength >= 0, raw.count >= 8 + headerLength else {
            throw SteamProtocolError.protocolViolation("Steam 包头长度非法：\(headerLength)")
        }
        let headerData = raw.subdata(in: 8 ..< (8 + headerLength))
        let bodyData = raw.subdata(in: (8 + headerLength) ..< raw.count)
        let header = try ProtoMessage(headerData)
        return SteamPacket(emsg: baseMessageId(messageId), header: header, body: bodyData)
    }

    public static func peekMessageId(_ raw: Data) -> Int32? {
        guard raw.count >= 4 else { return nil }
        return baseMessageId(raw.readLittleEndianInt32(at: 0))
    }

    /// Expands an EMsg.Multi payload into its nested packets.
    public static func expandMulti(body: Data) throws -> [Data] {
        let multi = try ProtoMessage(body)
        let unzippedSize = Int(multi.uint32(1))
        let payload = multi.data(2)

        var stream = payload
        if unzippedSize > 0 {
            guard let inflated = Gzip.inflate(payload, expectedSize: unzippedSize) else {
                throw SteamProtocolError.protocolViolation("Multi 数据包 gzip 解压失败")
            }
            stream = inflated
        }

        var packets: [Data] = []
        var cursor = 0
        while cursor + 4 <= stream.count {
            let length = Int(stream.readLittleEndianInt32(at: cursor))
            cursor += 4
            guard length > 0, cursor + length <= stream.count else {
                throw SteamProtocolError.protocolViolation("Multi 子包长度非法：\(length)")
            }
            packets.append(stream.subdata(in: cursor ..< (cursor + length)))
            cursor += length
        }
        return packets
    }
}

public enum Gzip {
    public static func inflate(_ data: Data, expectedSize: Int) -> Data? {
        guard expectedSize > 0 else { return nil }
        var output = [UInt8](repeating: 0, count: expectedSize)
        var written = 0
        return data.withUnsafeBytes { raw -> Data? in
            guard let base = raw.baseAddress else { return nil }
            let status = output.withUnsafeMutableBytes { dest -> Int32 in
                guard let destBase = dest.baseAddress else { return -1 }
                return wsi_inflate_gzip(base, data.count, destBase, expectedSize, &written)
            }
            guard status == 0 else { return nil }
            return Data(output[0 ..< written])
        }
    }
}

extension Data {
    func readLittleEndianInt32(at offset: Int) -> Int32 {
        guard offset + 4 <= count else { return 0 }
        let base = startIndex + offset
        var value: Int32 = 0
        for index in 0 ..< 4 {
            value |= Int32(self[base + index]) << Int32(8 * index)
        }
        return value
    }

    mutating func appendLittleEndian(_ value: Int32) {
        for index in 0 ..< 4 {
            append(UInt8(truncatingIfNeeded: value >> Int32(8 * index)))
        }
    }
}
