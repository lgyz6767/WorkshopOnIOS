import Foundation
#if canImport(CShims)
import CShims
#endif

public enum ChunkProcessor {
    private static let vzstdPrefix: [UInt8] = [0x56, 0x53, 0x5A, 0x61] // VSZa
    private static let vzipPrefix: [UInt8] = [0x56, 0x5A, 0x61]       // VZa
    private static let zipPrefix: [UInt8] = [0x50, 0x4B, 0x03, 0x04]  // PK..

    public static func process(raw: Data, chunk: ManifestChunk, depotKey: Data?) throws -> Data {
        let decompressed: Data
        if let depotKey, !depotKey.isEmpty {
            decompressed = try decryptThenDecompress(raw: raw, depotKey: depotKey, chunk: chunk)
        } else if raw.hasPrefix(vzstdPrefix) {
            decompressed = try decompressVZstd(raw, chunk: chunk)
        } else if raw.hasPrefix(vzipPrefix) {
            decompressed = try decompressVZip(raw, chunk: chunk)
        } else if raw.hasPrefix(zipPrefix) {
            decompressed = try ZipArchive.extractFirstEntry(raw)
        } else if raw.count == chunk.uncompressedLength {
            decompressed = raw
        } else {
            throw WorkshopError.chunk("区块 \(chunk.idHex) 看起来已加密，但当前没有 Depot 密钥")
        }

        guard decompressed.count == chunk.uncompressedLength else {
            throw WorkshopError.chunk("区块 \(chunk.idHex) 长度不匹配（期望 \(chunk.uncompressedLength)，实际 \(decompressed.count)）")
        }
        let checksum = Adler32.checksum(decompressed)
        guard checksum == chunk.checksum else {
            throw WorkshopError.checksum("区块 \(chunk.idHex) Adler32 不匹配")
        }
        return decompressed
    }

    private static func decryptThenDecompress(raw: Data, depotKey: Data, chunk: ManifestChunk) throws -> Data {
        guard depotKey.count == 32 else { throw WorkshopError.invalidDepotKey }
        guard raw.count > 16 else { throw WorkshopError.chunk("区块数据过短") }
        let iv = try PlatformCrypto.aesECB(key: depotKey, data: raw.prefix(16).data, decrypt: true)
        let decrypted = try PlatformCrypto.aesCBCPKCS7(
            key: depotKey,
            iv: iv,
            data: raw.suffix(from: 16).data,
            decrypt: true
        )
        if decrypted.hasPrefix(vzstdPrefix) {
            return try decompressVZstd(decrypted, chunk: chunk)
        } else if decrypted.hasPrefix(vzipPrefix) {
            return try decompressVZip(decrypted, chunk: chunk)
        } else if decrypted.hasPrefix(zipPrefix) {
            return try ZipArchive.extractFirstEntry(decrypted)
        }
        throw WorkshopError.chunk("解密后的区块压缩格式不受支持")
    }

    private static func decompressVZstd(_ raw: Data, chunk: ManifestChunk) throws -> Data {
        guard raw.count >= 15 else { throw WorkshopError.chunk("VZstd 数据过短") }
        let expectedSize = Int(raw.le32(at: raw.count - 11))
        let compressed = raw.subdata(in: 8 ..< (raw.count - 15))
        guard expectedSize > 0 else { throw WorkshopError.chunk("VZstd 长度非法") }
        var output = [UInt8](repeating: 0, count: expectedSize)
        let written: Int = compressed.withUnsafeBytes { src -> Int in
            guard let srcBase = src.baseAddress else { return -1 }
            return output.withUnsafeMutableBytes { dst -> Int in
                guard let dstBase = dst.baseAddress else { return -1 }
                return wsi_zstd_decompress(srcBase, compressed.count, dstBase, expectedSize)
            }
        }
        guard written == expectedSize else {
            throw WorkshopError.chunk("VZstd 解压失败（\(written)）")
        }
        return Data(output)
    }

    private static func decompressVZip(_ raw: Data, chunk: ManifestChunk) throws -> Data {
        // 7-byte header, 5-byte LZMA properties, payload, 10-byte footer.
        guard raw.count >= 12 + 10 else { throw WorkshopError.chunk("VZip 数据过短") }
        let footerOffset = raw.count - 10
        let headerMagic = raw.le16(at: 0)
        guard headerMagic == 0x5A56, raw[raw.startIndex + 2] == UInt8(ascii: "a") else {
            throw WorkshopError.chunk("VZip 头部非法")
        }
        let uncompressedSize = Int(raw.le32(at: footerOffset + 4))
        guard raw.le16(at: footerOffset + 8) == 0x767A else {
            throw WorkshopError.chunk("VZip 尾部非法")
        }
        guard uncompressedSize > 0 else { throw WorkshopError.chunk("VZip 长度非法") }

        let props = raw.subdata(in: 6 ..< 11)
        let payload = raw.subdata(in: 11 ..< footerOffset)
        var output = [UInt8](repeating: 0, count: uncompressedSize)
        var written = 0

        let status: Int32 = props.withUnsafeBytes { propBytes -> Int32 in
            guard let propBase = propBytes.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return -1 }
            return payload.withUnsafeBytes { src -> Int32 in
                guard let srcBase = src.baseAddress else { return -1 }
                return output.withUnsafeMutableBytes { dst -> Int32 in
                    guard let dstBase = dst.baseAddress else { return -1 }
                    return wsi_lzma_decode(propBase, 5, srcBase, payload.count, dstBase, uncompressedSize, &written)
                }
            }
        }
        guard status == 0, written == uncompressedSize else {
            throw WorkshopError.chunk("VZip 解压失败（status=\(status)）")
        }
        return Data(output)
    }
}

extension Data {
    func hasPrefix(_ prefix: [UInt8]) -> Bool {
        guard count >= prefix.count else { return false }
        let base = startIndex
        for index in 0 ..< prefix.count where self[base + index] != prefix[index] {
            return false
        }
        return true
    }
}
