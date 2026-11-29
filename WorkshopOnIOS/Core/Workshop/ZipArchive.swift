import Foundation
#if canImport(CShims)
#if canImport(CShims)
import CShims
#endif
#endif

/// Steam's chunk checksum is Adler-32 (mod 65521) over the uncompressed bytes.
public enum Adler32 {
    /// Valve's variant of Adler32 starts the low accumulator at 0, unlike the
    /// zlib/zip definition where it starts at 1. Steam manifest chunk checksums
    /// use the Valve variant.
    public static func checksum(_ data: Data) -> UInt32 {
        var a: UInt32 = 0
        var b: UInt32 = 0
        let mod: UInt32 = 65521
        data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return }
            for index in 0 ..< data.count {
                a = (a + UInt32(base[index])) % mod
                b = (b + a) % mod
            }
        }
        return (b << 16) | a
    }
}

public enum ZipError: Error, LocalizedError, Sendable {
    case invalidArchive(String)
    case unsupportedMethod(Int)
    case inflateFailed

    public var errorDescription: String? {
        switch self {
        case let .invalidArchive(detail): return "ZIP 结构异常：\(detail)"
        case let .unsupportedMethod(method): return "不支持的 ZIP 压缩方法：\(method)"
        case .inflateFailed: return "ZIP 解压失败"
        }
    }
}

/// Extracts the first entry of a single-file ZIP payload (Steam CDN chunks).
public enum ZipArchive {
    public static func extractFirstEntry(_ data: Data) throws -> Data {
        guard data.count > 30 else { throw ZipError.invalidArchive("数据过短") }

        guard let eocd = findEndOfCentralDirectory(data) else {
            throw ZipError.invalidArchive("未找到中央目录结尾")
        }
        let entryCount = Int(data.le16(at: eocd + 10))
        guard entryCount > 0 else { throw ZipError.invalidArchive("压缩包为空") }
        let directoryOffset = Int(data.le32(at: eocd + 16))
        guard directoryOffset >= 0, directoryOffset + 46 <= data.count else {
            throw ZipError.invalidArchive("中央目录偏移非法")
        }
        guard data.le32(at: directoryOffset) == 0x0201_4b50 else {
            throw ZipError.invalidArchive("中央目录签名错误")
        }

        let method = Int(data.le16(at: directoryOffset + 10))
        let compressedSize = Int(data.le32(at: directoryOffset + 20))
        let uncompressedSize = Int(data.le32(at: directoryOffset + 24))
        let nameLength = Int(data.le16(at: directoryOffset + 28))
        let extraLength = Int(data.le16(at: directoryOffset + 30))
        let commentLength = Int(data.le16(at: directoryOffset + 32))
        let localOffset = Int(data.le32(at: directoryOffset + 42))
        _ = nameLength + extraLength + commentLength

        guard localOffset >= 0, localOffset + 30 <= data.count else {
            throw ZipError.invalidArchive("本地文件头偏移非法")
        }
        guard data.le32(at: localOffset) == 0x0403_4b50 else {
            throw ZipError.invalidArchive("本地文件头签名错误")
        }
        let localNameLength = Int(data.le16(at: localOffset + 26))
        let localExtraLength = Int(data.le16(at: localOffset + 28))
        let dataStart = localOffset + 30 + localNameLength + localExtraLength
        guard dataStart + compressedSize <= data.count else {
            throw ZipError.invalidArchive("压缩数据越界")
        }

        let payload = data.subdata(in: dataStart ..< (dataStart + compressedSize))
        switch method {
        case 0:
            return payload
        case 8:
            guard let inflated = Inflate.raw(payload, expectedSize: uncompressedSize) else {
                throw ZipError.inflateFailed
            }
            return inflated
        default:
            throw ZipError.unsupportedMethod(method)
        }
    }

    private static func findEndOfCentralDirectory(_ data: Data) -> Int? {
        let minimumOffset = max(0, data.count - 65_557)
        var offset = data.count - 22
        while offset >= minimumOffset {
            if data.le32(at: offset) == 0x0605_4b50 {
                return offset
            }
            offset -= 1
        }
        return nil
    }
}

public enum Inflate {
    public static func raw(_ data: Data, expectedSize: Int) -> Data? {
        guard expectedSize > 0, expectedSize <= 256 * 1024 * 1024 else { return nil }
        var output = [UInt8](repeating: 0, count: expectedSize)
        var written = 0
        let status: Int32 = data.withUnsafeBytes { raw -> Int32 in
            guard let base = raw.baseAddress else { return -1 }
            return output.withUnsafeMutableBytes { dest -> Int32 in
                guard let destBase = dest.baseAddress else { return -1 }
                return wsi_inflate_raw(base, data.count, destBase, expectedSize, &written)
            }
        }
        guard status == 0 else { return nil }
        return Data(output[0 ..< written])
    }
}

extension Data {
    func le16(at offset: Int) -> UInt16 {
        guard offset + 2 <= count else { return 0 }
        let base = startIndex + offset
        return UInt16(self[base]) | (UInt16(self[base + 1]) << 8)
    }

    func le32(at offset: Int) -> UInt32 {
        guard offset + 4 <= count else { return 0 }
        let base = startIndex + offset
        var value: UInt32 = 0
        for index in 0 ..< 4 {
            value |= UInt32(self[base + index]) << UInt32(8 * index)
        }
        return value
    }
}
