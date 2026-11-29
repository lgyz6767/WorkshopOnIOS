import Foundation

#if canImport(CommonCrypto)
import CommonCrypto
#endif

#if canImport(Security)
import Security
#endif

#if canImport(CShims)
import CShims
#endif

public enum CryptoError: Error, LocalizedError, Sendable {
    case unsupported
    case invalidKey(String)
    case operationFailed(String)

    public var errorDescription: String? {
        switch self {
        case .unsupported:
            return "当前平台不支持该加密操作"
        case let .invalidKey(detail):
            return "密钥无效：\(detail)"
        case let .operationFailed(detail):
            return "加密操作失败：\(detail)"
        }
    }
}

public enum PlatformCrypto {
    // MARK: - RSA (PKCS#1 v1.5)

    public static func rsaEncryptPKCS1(plaintext: Data, modulusHex: String, exponentHex: String) throws -> Data {
        #if canImport(Security)
        let modulus = try hexToData(modulusHex)
        let exponent = try hexToData(exponentHex)
        let der = DER.rsaPublicKey(modulus: modulus, exponent: exponent)
        let attributes: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass as String: kSecAttrKeyClassPublic,
            kSecAttrKeySizeInBits as String: modulus.count * 8,
        ]
        var error: Unmanaged<CFError>?
        guard let key = SecKeyCreateWithData(der as CFData, attributes as CFDictionary, &error) else {
            throw CryptoError.invalidKey((error?.takeRetainedValue() as Error?)?.localizedDescription ?? "无法创建 RSA 公钥")
        }
        guard let encrypted = SecKeyCreateEncryptedData(key, .rsaEncryptionPKCS1, plaintext as CFData, &error) else {
            throw CryptoError.operationFailed((error?.takeRetainedValue() as Error?)?.localizedDescription ?? "RSA 加密失败")
        }
        return encrypted as Data
        #else
        throw CryptoError.unsupported
        #endif
    }

    // MARK: - AES

    /// AES/ECB/NoPadding (used to derive VZip/manifest-name IVs).
    public static func aesECB(key: Data, data: Data, decrypt: Bool) throws -> Data {
        try aes(key: key, iv: Data(), data: data, decrypt: decrypt, padding: false)
    }

    /// AES/CBC/PKCS7 (Steam depot chunks and encrypted manifest names).
    public static func aesCBCPKCS7(key: Data, iv: Data, data: Data, decrypt: Bool) throws -> Data {
        try aes(key: key, iv: iv, data: data, decrypt: decrypt, padding: true)
    }

    private static func aes(key: Data, iv: Data, data: Data, decrypt: Bool, padding: Bool) throws -> Data {
        #if canImport(CommonCrypto)
        guard [16, 24, 32].contains(key.count) else {
            throw CryptoError.invalidKey("AES 密钥长度必须为 16/24/32 字节")
        }
        let outputCapacity = data.count + kCCBlockSizeAES128
        var output = [UInt8](repeating: 0, count: outputCapacity)
        var outputLength = 0
        let options: UInt32 = padding ? UInt32(kCCOptionPKCS7Padding) : 0
        let status: CCCryptorStatus = key.withUnsafeBytes { keyBytes in
            data.withUnsafeBytes { dataBytes in
                iv.withUnsafeBytes { ivBytes in
                    CCCrypt(
                        CCOperation(decrypt ? kCCDecrypt : kCCEncrypt),
                        CCAlgorithm(kCCAlgorithmAES),
                        options,
                        keyBytes.baseAddress, key.count,
                        iv.isEmpty ? nil : ivBytes.baseAddress,
                        dataBytes.baseAddress, data.count,
                        &output, outputCapacity, &outputLength
                    )
                }
            }
        }
        guard status == kCCSuccess else {
            throw CryptoError.operationFailed("CCCrypt status=\(status)")
        }
        return Data(output[0 ..< outputLength])
        #elseif canImport(CShims)
        guard decrypt else { throw CryptoError.unsupported }
        guard [16, 24, 32].contains(key.count), data.count % 16 == 0 else {
            throw CryptoError.invalidKey("AES 解密要求 16 字节对齐")
        }
        var output = [UInt8](repeating: 0, count: data.count + 16)
        let written: Int32 = key.withUnsafeBytes { keyBytes in
            data.withUnsafeBytes { dataBytes in
                output.withUnsafeMutableBytes { outBytes in
                    guard let keyBase = keyBytes.baseAddress, let srcBase = dataBytes.baseAddress,
                          let outBase = outBytes.baseAddress else { return -1 }
                    if padding {
                        return iv.withUnsafeBytes { ivBytes in
                            wsi_aes_cbc_decrypt_pkcs7(
                                keyBase.assumingMemoryBound(to: UInt8.self), Int32(key.count),
                                iv.isEmpty ? nil : ivBytes.baseAddress?.assumingMemoryBound(to: UInt8.self),
                                srcBase.assumingMemoryBound(to: UInt8.self), data.count,
                                outBase.assumingMemoryBound(to: UInt8.self)
                            )
                        }
                    }
                    return wsi_aes_ecb_decrypt(
                        keyBase.assumingMemoryBound(to: UInt8.self), Int32(key.count),
                        srcBase.assumingMemoryBound(to: UInt8.self), data.count,
                        outBase.assumingMemoryBound(to: UInt8.self)
                    )
                }
            }
        }
        guard written >= 0 else {
            throw CryptoError.operationFailed("AES 解密失败")
        }
        return Data(output[0 ..< Int(written)])
        #else
        throw CryptoError.unsupported
        #endif
    }

    public static func hexToData(_ hex: String) throws -> Data {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleaned.count % 2 == 0 else { throw CryptoError.invalidKey("十六进制长度非法") }
        var bytes = [UInt8]()
        bytes.reserveCapacity(cleaned.count / 2)
        var index = cleaned.startIndex
        while index < cleaned.endIndex {
            let next = cleaned.index(index, offsetBy: 2)
            guard let byte = UInt8(cleaned[index ..< next], radix: 16) else {
                throw CryptoError.invalidKey("非法十六进制字符")
            }
            bytes.append(byte)
            index = next
        }
        return Data(bytes)
    }
}

/// Minimal DER encoder for RSA public keys.
public enum DER {
    public static func rsaPublicKey(modulus: Data, exponent: Data) -> Data {
        let modulusInteger = integer(modulus)
        let exponentInteger = integer(exponent)
        let content = modulusInteger + exponentInteger
        return Data([0x30]) + length(content.count) + content
    }

    public static func integer(_ value: Data) -> Data {
        var bytes = [UInt8](value)
        while bytes.count > 1, bytes[0] == 0 {
            bytes.removeFirst()
        }
        if let first = bytes.first, first & 0x80 != 0 {
            bytes.insert(0, at: 0)
        }
        return Data([0x02]) + length(bytes.count) + Data(bytes)
    }

    public static func length(_ count: Int) -> Data {
        if count < 0x80 {
            return Data([UInt8(count)])
        }
        var bytes = [UInt8]()
        var remaining = count
        while remaining > 0 {
            bytes.insert(UInt8(remaining & 0xFF), at: 0)
            remaining >>= 8
        }
        return Data([0x80 | UInt8(bytes.count)] + bytes)
    }
}
