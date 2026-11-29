import Foundation
import WorkshopCore

enum SelfTests {
    static func run() throws {
        try sha1()
        try adler()
        try protobuf()
        try packets()
        print("ALL SELF TESTS PASSED")
    }

    private static func sha1() throws {
        let digest = SHA1.hex(SHA1.hash(Data("abc".utf8)))
        guard digest == "a9993e364706816aba3e25717850c26c9cd0d89d" else {
            throw TestFailure("SHA1 mismatch: \(digest)")
        }
        let empty = SHA1.hex(SHA1.hash(Data()))
        guard empty == "da39a3ee5e6b4b0d3255bfef95601890afd80709" else {
            throw TestFailure("SHA1 empty mismatch: \(empty)")
        }
        print("SHA1 ok")
    }

    private static func adler() throws {
        let value = Adler32.checksum(Data("abc".utf8))
        guard value == 0x024A_0126 else {
            throw TestFailure("Adler32 mismatch: \(String(format: "%08X", value))")
        }
        print("Adler32 ok")
    }

    private static func protobuf() throws {
        var writer = ProtoWriter()
        writer.putUInt32(65581, field: 1)
        writer.putInt32(-500, field: 7)
        writer.putString("hello", field: 12)
        writer.putFixed64(0x1122_3344_5566_7788, field: 8)
        writer.putBool(true, field: 100)

        let message = try ProtoMessage(writer.data)
        guard message.uint32(1) == 65581 else { throw TestFailure("varint field") }
        guard message.int32(7) == -500 else { throw TestFailure("negative int32 field: \(message.int32(7))") }
        guard message.string(12) == "hello" else { throw TestFailure("string field") }
        guard message.uint64(8) == 0x1122_3344_5566_7788 else { throw TestFailure("fixed64 field") }
        guard message.bool(100) else { throw TestFailure("bool field") }
        print("protobuf ok")
    }

    private static func packets() throws {
        var header = ProtoWriter()
        header.putFixed64(0x1100_0001_0000_0001, field: 1)
        header.putFixed64(42, field: 11)
        let body = Data([1, 2, 3, 4])
        let raw = SteamPacketCodec.encode(emsg: SteamEMsg.clientLogOnResponse, header: header, body: body)
        let packet = try SteamPacketCodec.decode(raw)
        guard packet.emsg == SteamEMsg.clientLogOnResponse else { throw TestFailure("emsg") }
        guard packet.header.uint64(11) == 42 else { throw TestFailure("jobid") }
        guard packet.body == body else { throw TestFailure("body") }
        print("packet codec ok")
    }
}

struct TestFailure: Error, CustomStringConvertible {
    let message: String
    init(_ message: String) { self.message = message }
    var description: String { message }
}
