import Foundation

#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

public enum SteamMachineID {
    private static let storageKey = "steam.machine.id.blob"

    /// Steam's machine id is a binary KeyValues blob ("MessageObject" with
    /// BB3/FF2/3B3 SHA-1 digests). It must stay stable across launches.
    public static func defaultValue() -> Data {
        if let cached = UserDefaults.standard.data(forKey: storageKey), !cached.isEmpty {
            return cached
        }
        var guid = Data()
        if let stored = UserDefaults.standard.string(forKey: "steam.machine.guid") {
            guid = Data(stored.utf8)
        } else {
            let generated = UUID().uuidString
            UserDefaults.standard.set(generated, forKey: "steam.machine.guid")
            guid = Data(generated.utf8)
        }
        let blob = build(
            machineGuidSource: guid,
            macAddressSource: Data("\(String(decoding: guid, as: UTF8.self))-mac".utf8),
            diskIdSource: Data("\(String(decoding: guid, as: UTF8.self))-disk".utf8)
        )
        UserDefaults.standard.set(blob, forKey: storageKey)
        return blob
    }

    public static func build(machineGuidSource: Data, macAddressSource: Data, diskIdSource: Data) -> Data {
        var output = Data()
        writeNodeStart(&output, name: "MessageObject")
        writeString(&output, name: "BB3", value: SHA1.hex(SHA1.hash(machineGuidSource)))
        writeString(&output, name: "FF2", value: SHA1.hex(SHA1.hash(macAddressSource)))
        writeString(&output, name: "3B3", value: SHA1.hex(SHA1.hash(diskIdSource)))
        output.append(8) // KEY_VALUE_TYPE_END
        output.append(8)
        return output
    }

    private static func writeNodeStart(_ output: inout Data, name: String) {
        output.append(0)
        writeNullTerminated(&output, name)
    }

    private static func writeString(_ output: inout Data, name: String, value: String) {
        output.append(1)
        writeNullTerminated(&output, name)
        writeNullTerminated(&output, value)
    }

    private static func writeNullTerminated(_ output: inout Data, _ value: String) {
        output.append(contentsOf: [UInt8](value.utf8))
        output.append(0)
    }

    /// Obfuscated private IPv4 used in CMsgClientLogon.
    public static func obfuscatedPrivateIPv4() -> UInt32 {
        localIPv4().map { $0 ^ 0xBAAD_F00D } ?? (0x7F00_0001 ^ 0xBAAD_F00D)
    }

    public static func localIPv4() -> UInt32? {
        var addresses: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addresses) == 0, let first = addresses else { return nil }
        defer { freeifaddrs(addresses) }

        var pointer: UnsafeMutablePointer<ifaddrs>? = first
        while let current = pointer {
            defer { pointer = current.pointee.ifa_next }
            guard let address = current.pointee.ifa_addr else { continue }
            let flags = Int32(current.pointee.ifa_flags)
            guard flags & Int32(IFF_UP) != 0, flags & Int32(IFF_LOOPBACK) == 0 else { continue }
            guard address.pointee.sa_family == sa_family_t(AF_INET) else { continue }
            var octets = [UInt8](repeating: 0, count: 4)
            withUnsafePointer(to: address.pointee) { sockaddrPointer in
                sockaddrPointer.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { sockaddrIn in
                    withUnsafeBytes(of: sockaddrIn.pointee.sin_addr) { raw in
                        for index in 0 ..< 4 {
                            octets[index] = raw[index]
                        }
                    }
                }
            }
            if octets[0] == 0 && octets[1] == 0 { continue }
            return (UInt32(octets[0]) << 24) | (UInt32(octets[1]) << 16) | (UInt32(octets[2]) << 8) | UInt32(octets[3])
        }
        return nil
    }
}
