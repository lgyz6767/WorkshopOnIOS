import Foundation

public struct ManifestChunk: Sendable, Hashable {
    public let id: [UInt8]
    public let checksum: UInt32
    public let offset: Int64
    public let compressedLength: Int
    public let uncompressedLength: Int

    public var idHex: String {
        id.map { String(format: "%02X", $0) }.joined()
    }
}

public struct ManifestFile: Sendable {
    public let path: String
    public let size: Int64
    public let flags: UInt32
    public let shaContent: Data
    public let linkTarget: String?
    public let chunks: [ManifestChunk]
}

public struct DepotManifest: Sendable {
    public let depotId: UInt32
    public let manifestId: UInt64
    public let createdAt: Date
    public let encryptedCrc: UInt32
    public let filenamesEncrypted: Bool
    public let files: [ManifestFile]

    public func uniqueChunks() -> [ManifestChunk] {
        var seen = Set<String>()
        var result: [ManifestChunk] = []
        for file in files {
            for chunk in file.chunks where !seen.contains(chunk.idHex) {
                seen.insert(chunk.idHex)
                result.append(chunk)
            }
        }
        return result
    }

    public func decryptFilenames(depotKey: Data) throws -> DepotManifest {
        guard filenamesEncrypted else { return self }
        guard depotKey.count == 32 else {
            throw WorkshopError.invalidDepotKey
        }
        let decryptedFiles = try files.map { file -> ManifestFile in
            ManifestFile(
                path: try decryptName(file.path, key: depotKey),
                size: file.size,
                flags: file.flags,
                shaContent: file.shaContent,
                linkTarget: try file.linkTarget.map { try decryptName($0, key: depotKey) },
                chunks: file.chunks
            )
        }.sorted { $0.path.localizedCaseInsensitiveCompare($1.path) == .orderedAscending }

        return DepotManifest(
            depotId: depotId,
            manifestId: manifestId,
            createdAt: createdAt,
            encryptedCrc: encryptedCrc,
            filenamesEncrypted: false,
            files: decryptedFiles
        )
    }

    private func decryptName(_ encoded: String, key: Data) throws -> String {
        let sanitized = String(encoded.filter { $0 > " " })
        guard let encrypted = Data(base64Encoded: sanitized), encrypted.count > 16 else {
            throw WorkshopError.manifestNameDecryption
        }
        let iv = try PlatformCrypto.aesECB(key: key, data: encrypted.prefix(16).data, decrypt: true)
        let decrypted = try PlatformCrypto.aesCBCPKCS7(
            key: key,
            iv: iv,
            data: encrypted.suffix(from: 16).data,
            decrypt: true
        )
        var trimmed = [UInt8](decrypted)
        while let last = trimmed.last, last == 0 {
            trimmed.removeLast()
        }
        let name = String(decoding: trimmed, as: UTF8.self)
        return name.replacingOccurrences(of: "\\", with: "/")
    }
}

public enum DepotManifestParser {
    private static let payloadMagic: UInt32 = 0x71F6_17D0
    private static let metadataMagic: UInt32 = 0x1F48_12BE
    private static let signatureMagic: UInt32 = 0x1B81_B817
    private static let endMagic: UInt32 = 0x32C4_15AB

    public static func parse(_ data: Data) throws -> DepotManifest {
        var cursor = 0
        var payload: ProtoMessage?
        var metadata: ProtoMessage?

        while cursor + 4 <= data.count {
            let magic = data.le32(at: cursor)
            cursor += 4
            switch magic {
            case payloadMagic:
                guard cursor + 4 <= data.count else { throw WorkshopError.manifestMalformed("payload 长度缺失") }
                let length = Int(data.le32(at: cursor))
                cursor += 4
                guard cursor + length <= data.count else { throw WorkshopError.manifestMalformed("payload 越界") }
                payload = try ProtoMessage(data.subdata(in: cursor ..< (cursor + length)))
                cursor += length
            case metadataMagic:
                guard cursor + 4 <= data.count else { throw WorkshopError.manifestMalformed("metadata 长度缺失") }
                let length = Int(data.le32(at: cursor))
                cursor += 4
                guard cursor + length <= data.count else { throw WorkshopError.manifestMalformed("metadata 越界") }
                metadata = try ProtoMessage(data.subdata(in: cursor ..< (cursor + length)))
                cursor += length
            case signatureMagic:
                guard cursor + 4 <= data.count else { throw WorkshopError.manifestMalformed("signature 长度缺失") }
                let length = Int(data.le32(at: cursor))
                cursor += 4 + length
            case endMagic:
                cursor = data.count
            default:
                throw WorkshopError.manifestMalformed("未知区块 magic=\(String(format: "0x%08X", magic))")
            }
        }

        guard let payload else { throw WorkshopError.manifestMalformed("缺少 payload") }
        guard let metadata else { throw WorkshopError.manifestMalformed("缺少 metadata") }

        let filenamesEncrypted = metadata.bool(4)
        let files: [ManifestFile] = payload.repeatedMessages(1).map { mapping in
            let rawPath = mapping.string(1).trimmedManifestString
            let rawLink = mapping.string(7).trimmedManifestString
            return ManifestFile(
                path: filenamesEncrypted ? rawPath : rawPath.replacingOccurrences(of: "\\", with: "/"),
                size: Int64(truncatingIfNeeded: mapping.uint64(2)),
                flags: UInt32(truncatingIfNeeded: mapping.uint64(3)),
                shaContent: mapping.data(5),
                linkTarget: rawLink.isEmpty ? nil : (filenamesEncrypted ? rawLink : rawLink.replacingOccurrences(of: "\\", with: "/")),
                chunks: mapping.repeatedMessages(6).map { chunk in
                    ManifestChunk(
                        id: [UInt8](chunk.data(1)),
                        checksum: UInt32(truncatingIfNeeded: chunk.uint64(2)),
                        offset: Int64(truncatingIfNeeded: chunk.uint64(3)),
                        compressedLength: Int(chunk.uint32(5)),
                        uncompressedLength: Int(chunk.uint32(4))
                    )
                }
            )
        }

        return DepotManifest(
            depotId: metadata.uint32(1),
            manifestId: metadata.uint64(2),
            createdAt: Date(timeIntervalSince1970: TimeInterval(metadata.uint32(3))),
            encryptedCrc: metadata.uint32(8),
            filenamesEncrypted: filenamesEncrypted,
            files: files
        )
    }
}

private extension String {
    var trimmedManifestString: String {
        trimmingCharacters(in: CharacterSet(charactersIn: " \t\r\n\u{0}"))
    }
}

extension Data {
    var bytes: [UInt8] { [UInt8](self) }
    var prefix16: Data { subdata(in: 0 ..< Swift.min(16, count)) }

    var data: Data { self }
}
