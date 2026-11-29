import Foundation

/// Minimal protobuf wire codec. Steam's CM protocol only needs varint, fixed32,
/// fixed64 and length-delimited fields, so a full code generator is unnecessary.
public enum ProtoWireType: UInt8, Sendable {
    case varint = 0
    case fixed64 = 1
    case lengthDelimited = 2
    case fixed32 = 5
}

public enum ProtoError: Error, Sendable {
    case truncated
    case invalidWireType(Int)
    case invalidLength(Int)
    case invalidUtf8
}

public struct ProtoField: Sendable {
    public let number: Int
    public let wireType: ProtoWireType
    public let varint: UInt64
    public let bytes: [UInt8]

    public var string: String { String(decoding: bytes, as: UTF8.self) }
    public var data: Data { Data(bytes) }
    public var bool: Bool { varint != 0 }
    public var int32: Int32 { Int32(bitPattern: UInt32(truncatingIfNeeded: varint)) }
    public var uint32: UInt32 { UInt32(truncatingIfNeeded: varint) }
    public var uint64: UInt64 { varint }
    public var fixed64: UInt64 { varint }
    public var fixed32: UInt32 { UInt32(truncatingIfNeeded: varint) }
    public var float: Float { Float(bitPattern: UInt32(truncatingIfNeeded: varint)) }
}

public struct ProtoReader {
    private let bytes: [UInt8]
    public private(set) var index: Int = 0

    public init(_ data: Data) {
        self.bytes = [UInt8](data)
    }

    public init(_ bytes: [UInt8]) {
        self.bytes = bytes
    }

    public var isAtEnd: Bool { index >= bytes.count }

    public mutating func readVarint() throws -> UInt64 {
        var result: UInt64 = 0
        var shift: UInt64 = 0
        while true {
            guard index < bytes.count else { throw ProtoError.truncated }
            let byte = bytes[index]
            index += 1
            if shift >= 64 {
                throw ProtoError.truncated
            }
            result |= UInt64(byte & 0x7F) << shift
            if byte & 0x80 == 0 { return result }
            shift += 7
        }
    }

    public mutating func readTag() throws -> (number: Int, wireType: ProtoWireType)? {
        if isAtEnd { return nil }
        let tag = try readVarint()
        let number = Int(tag >> 3)
        guard let wireType = ProtoWireType(rawValue: UInt8(tag & 0x7)) else {
            throw ProtoError.invalidWireType(Int(tag & 0x7))
        }
        guard number > 0 else { throw ProtoError.truncated }
        return (number, wireType)
    }

    public mutating func readLengthDelimited() throws -> [UInt8] {
        let length = try readVarint()
        let count = Int(length)
        guard count >= 0, index + count <= bytes.count else { throw ProtoError.invalidLength(count) }
        let slice = Array(bytes[index ..< index + count])
        index += count
        return slice
    }

    public mutating func readFixed32() throws -> UInt32 {
        guard index + 4 <= bytes.count else { throw ProtoError.truncated }
        var value: UInt32 = 0
        for offset in 0 ..< 4 {
            value |= UInt32(bytes[index + offset]) << (8 * UInt32(offset))
        }
        index += 4
        return value
    }

    public mutating func readFixed64() throws -> UInt64 {
        guard index + 8 <= bytes.count else { throw ProtoError.truncated }
        var value: UInt64 = 0
        for offset in 0 ..< 8 {
            value |= UInt64(bytes[index + offset]) << (8 * UInt64(offset))
        }
        index += 8
        return value
    }

    public mutating func skip(_ wireType: ProtoWireType) throws {
        switch wireType {
        case .varint:
            _ = try readVarint()
        case .fixed64:
            _ = try readFixed64()
        case .lengthDelimited:
            _ = try readLengthDelimited()
        case .fixed32:
            _ = try readFixed32()
        }
    }
}

/// Parsed protobuf message that keeps every field for ad-hoc access.
public struct ProtoMessage: Sendable {
    private var fields: [Int: [ProtoField]] = [:]

    public init() {}

    public init(_ data: Data) throws {
        var reader = ProtoReader(data)
        try parse(&reader)
    }

    public init(_ bytes: [UInt8]) throws {
        var reader = ProtoReader(bytes)
        try parse(&reader)
    }

    private mutating func parse(_ reader: inout ProtoReader) throws {
        while let tag = try reader.readTag() {
            switch tag.wireType {
            case .varint:
                let value = try reader.readVarint()
                append(ProtoField(number: tag.number, wireType: .varint, varint: value, bytes: []))
            case .fixed64:
                let value = try reader.readFixed64()
                append(ProtoField(number: tag.number, wireType: .fixed64, varint: value, bytes: []))
            case .fixed32:
                let value = try reader.readFixed32()
                append(ProtoField(number: tag.number, wireType: .fixed32, varint: UInt64(value), bytes: []))
            case .lengthDelimited:
                let bytes = try reader.readLengthDelimited()
                append(ProtoField(number: tag.number, wireType: .lengthDelimited, varint: UInt64(bytes.count), bytes: bytes))
            }
        }
    }

    private mutating func append(_ field: ProtoField) {
        fields[field.number, default: []].append(field)
    }

    public func fieldList(_ number: Int) -> [ProtoField] {
        fields[number] ?? []
    }

    public func first(_ number: Int) -> ProtoField? {
        fields[number]?.first
    }

    public func has(_ number: Int) -> Bool {
        fields[number] != nil
    }

    /// Field numbers present in this message (debugging aid).
    public var fieldNumbers: [Int] {
        fields.keys.sorted()
    }

    public func uint64(_ number: Int, default defaultValue: UInt64 = 0) -> UInt64 {
        first(number)?.varint ?? defaultValue
    }

    public func uint32(_ number: Int, default defaultValue: UInt32 = 0) -> UInt32 {
        guard let field = first(number) else { return defaultValue }
        return UInt32(truncatingIfNeeded: field.varint)
    }

    public func int32(_ number: Int, default defaultValue: Int32 = 0) -> Int32 {
        guard let field = first(number) else { return defaultValue }
        return Int32(bitPattern: UInt32(truncatingIfNeeded: field.varint))
    }

    public func bool(_ number: Int, default defaultValue: Bool = false) -> Bool {
        guard let field = first(number) else { return defaultValue }
        return field.varint != 0
    }

    public func float(_ number: Int, default defaultValue: Float = 0) -> Float {
        guard let field = first(number) else { return defaultValue }
        return Float(bitPattern: UInt32(truncatingIfNeeded: field.varint))
    }

    public func string(_ number: Int, default defaultValue: String = "") -> String {
        guard let field = first(number), field.wireType == .lengthDelimited else { return defaultValue }
        return field.string
    }

    public func data(_ number: Int) -> Data {
        guard let field = first(number), field.wireType == .lengthDelimited else { return Data() }
        return field.data
    }

    public func message(_ number: Int) -> ProtoMessage? {
        guard let field = first(number), field.wireType == .lengthDelimited else { return nil }
        return try? ProtoMessage(field.bytes)
    }

    public func repeatedMessages(_ number: Int) -> [ProtoMessage] {
        fieldList(number).compactMap { field in
            guard field.wireType == .lengthDelimited else { return nil }
            return try? ProtoMessage(field.bytes)
        }
    }

    public func repeatedUInt64(_ number: Int) -> [UInt64] {
        fieldList(number).map(\.varint)
    }
    /// Reads a repeated integer field whether the wire uses packed or individual varints.
    public func repeatedUInt64Flexible(_ number: Int) -> [UInt64] {
        fieldList(number).flatMap { field -> [UInt64] in
            switch field.wireType {
            case .varint:
                return [field.varint]
            case .lengthDelimited:
                var reader = ProtoReader(field.bytes)
                var values: [UInt64] = []
                while !reader.isAtEnd {
                    guard let value = try? reader.readVarint() else { break }
                    values.append(value)
                }
                return values
            default:
                return []
            }
        }
    }
}

public struct ProtoWriter {
    private(set) var bytes: [UInt8] = []

    public init() {}

    public var data: Data { Data(bytes) }
    public var isEmpty: Bool { bytes.isEmpty }

    public mutating func putVarint(_ value: UInt64, field: Int) {
        guard value != 0 else { return }
        putTag(field: field, wireType: .varint)
        putRawVarint(value)
    }

    public mutating func putUInt32(_ value: UInt32, field: Int) {
        putVarint(UInt64(value), field: field)
    }

    public mutating func putInt32(_ value: Int32, field: Int) {
        guard value != 0 else { return }
        putTag(field: field, wireType: .varint)
        putRawVarint(UInt64(bitPattern: Int64(value)))
    }

    public mutating func putBool(_ value: Bool, field: Int) {
        guard value else { return }
        putTag(field: field, wireType: .varint)
        putRawVarint(1)
    }

    public mutating func putFixed64(_ value: UInt64, field: Int) {
        putTag(field: field, wireType: .fixed64)
        for shift in stride(from: 0, to: 64, by: 8) {
            bytes.append(UInt8((value >> UInt64(shift)) & 0xFF))
        }
    }

    public mutating func putFixed32(_ value: UInt32, field: Int) {
        putTag(field: field, wireType: .fixed32)
        for shift in stride(from: 0, to: 32, by: 8) {
            bytes.append(UInt8((value >> UInt32(shift)) & 0xFF))
        }
    }

    public mutating func putFloat(_ value: Float, field: Int) {
        putFixed32(value.bitPattern, field: field)
    }

    public mutating func putString(_ value: String, field: Int) {
        guard !value.isEmpty else { return }
        putBytes([UInt8](value.utf8), field: field)
    }

    public mutating func putData(_ value: Data, field: Int) {
        guard !value.isEmpty else { return }
        putBytes([UInt8](value), field: field)
    }

    public mutating func putBytes(_ value: [UInt8], field: Int) {
        guard !value.isEmpty else { return }
        putTag(field: field, wireType: .lengthDelimited)
        putRawVarint(UInt64(value.count))
        bytes.append(contentsOf: value)
    }

    public mutating func putMessage(_ value: ProtoWriter, field: Int) {
        guard !value.isEmpty else { return }
        putBytes(value.bytes, field: field)
    }

    private mutating func putTag(field: Int, wireType: ProtoWireType) {
        putRawVarint((UInt64(field) << 3) | UInt64(wireType.rawValue))
    }

    private mutating func putRawVarint(_ value: UInt64) {
        var remaining = value
        while remaining >= 0x80 {
            bytes.append(UInt8((remaining & 0x7F) | 0x80))
            remaining >>= 7
        }
        bytes.append(UInt8(remaining))
    }
}
