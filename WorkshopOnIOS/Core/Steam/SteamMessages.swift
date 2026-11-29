import Foundation

/// Builders for the subset of Steam protobuf messages used by this app.
public enum SteamMessages {
    public static func header(
        sessionId: Int32? = nil,
        steamId: UInt64? = nil,
        jobIdSource: UInt64? = nil,
        targetJobName: String? = nil
    ) -> ProtoWriter {
        var header = ProtoWriter()
        if let steamId { header.putFixed64(steamId, field: 1) }
        if let sessionId { header.putInt32(sessionId, field: 2) }
        if let jobIdSource { header.putFixed64(jobIdSource, field: 10) }
        if let targetJobName { header.putString(targetJobName, field: 12) }
        return header
    }

    public static func clientHello() -> Data {
        var body = ProtoWriter()
        body.putUInt32(SteamDefaults.protocolVersion, field: 1)
        return body.data
    }

    public static func logonAnonymous(machineId: Data, machineName: String, ipV4: UInt32) -> Data {
        var body = ProtoWriter()
        body.putUInt32(SteamDefaults.protocolVersion, field: 1)
        body.putUInt32(ipV4, field: 2) // deprecated obfuscated private ip
        body.putUInt32(1771, field: 5)
        body.putString("english", field: 6)
        body.putInt32(SteamDefaults.clientOsType, field: 7)
        var ipMessage = ProtoWriter()
        ipMessage.putUInt32(ipV4, field: 1)
        body.putMessage(ipMessage, field: 11)
        body.putData(machineId, field: 30)
        body.putString(machineName, field: 96)
        body.putBool(true, field: 102)
        return body.data
    }

    public static func logon(account: SteamAccountSession, machineId: Data, ipV4: UInt32) -> Data {
        var body = ProtoWriter()
        body.putUInt32(SteamDefaults.protocolVersion, field: 1)
        body.putUInt32(ipV4, field: 2)
        body.putUInt32(1771, field: 5)
        body.putString("english", field: 6)
        body.putInt32(SteamDefaults.clientOsType, field: 7)
        body.putBool(account.shouldRememberPassword, field: 8)
        var ipMessage = ProtoWriter()
        ipMessage.putUInt32(ipV4, field: 1)
        body.putMessage(ipMessage, field: 11)
        body.putData(machineId, field: 30)
        body.putString(account.accountName, field: 50)
        body.putString(account.machineName, field: 96)
        body.putBool(true, field: 102)
        body.putString(account.refreshToken, field: 108)
        return body.data
    }

    public static func getPasswordRSAPublicKey(accountName: String) -> Data {
        var body = ProtoWriter()
        body.putString(accountName, field: 1)
        return body.data
    }

    public struct DeviceDetails {
        public var friendlyName: String
        public var osType: Int32
        public var machineId: Data

        public init(friendlyName: String, osType: Int32 = SteamDefaults.clientOsType, machineId: Data) {
            self.friendlyName = friendlyName
            self.osType = osType
            self.machineId = machineId
        }
    }

    public static func beginAuthSessionViaCredentials(
        accountName: String,
        encryptedPassword: String,
        encryptionTimestamp: UInt64,
        websiteId: String,
        persistence: Int32,
        device: DeviceDetails,
        guardData: String?
    ) -> Data {
        var body = ProtoWriter()
        body.putString(accountName, field: 2)
        body.putString(encryptedPassword, field: 3)
        body.putVarint(encryptionTimestamp, field: 4)
        body.putBool(true, field: 5)
        body.putVarint(1, field: 6) // platform type: SteamClient
        body.putVarint(UInt64(max(persistence, 1)), field: 7)
        body.putString(websiteId, field: 8)

        var deviceWriter = ProtoWriter()
        deviceWriter.putString(device.friendlyName, field: 1)
        deviceWriter.putVarint(1, field: 2)
        deviceWriter.putInt32(device.osType, field: 3)
        deviceWriter.putData(device.machineId, field: 6)
        body.putMessage(deviceWriter, field: 9)

        if let guardData, !guardData.isEmpty {
            body.putString(guardData, field: 10)
        }
        return body.data
    }

    public static func updateAuthSessionWithSteamGuardCode(clientId: UInt64, steamId: UInt64, code: String, codeType: Int32) -> Data {
        var body = ProtoWriter()
        body.putVarint(clientId, field: 1)
        body.putFixed64(steamId, field: 2)
        body.putString(code, field: 3)
        body.putVarint(UInt64(max(codeType, 0)), field: 4)
        return body.data
    }

    public static func pollAuthSessionStatus(clientId: UInt64, requestId: Data) -> Data {
        var body = ProtoWriter()
        body.putVarint(clientId, field: 1)
        body.putData(requestId, field: 2)
        return body.data
    }

    public static func generateAccessTokenForApp(account: SteamAccountSession, allowRenewal: Bool) -> Data {
        var body = ProtoWriter()
        body.putString(account.refreshToken, field: 1)
        body.putFixed64(account.steamId, field: 2)
        body.putVarint(allowRenewal ? 1 : 0, field: 3)
        return body.data
    }

    public static func serversForSteamPipe(cellId: UInt32, maxServers: UInt32) -> Data {
        var body = ProtoWriter()
        body.putUInt32(cellId, field: 1)
        body.putUInt32(maxServers, field: 2)
        return body.data
    }

    public static func manifestRequestCode(appId: UInt32, depotId: UInt32, manifestId: UInt64) -> Data {
        var body = ProtoWriter()
        body.putUInt32(appId, field: 1)
        body.putUInt32(depotId, field: 2)
        body.putVarint(manifestId, field: 3)
        return body.data
    }

    public static func cdnAuthToken(appId: UInt32, depotId: UInt32, hostName: String) -> Data {
        var body = ProtoWriter()
        body.putUInt32(depotId, field: 1)
        body.putString(hostName, field: 2)
        body.putUInt32(appId, field: 3)
        return body.data
    }

    public static func depotDecryptionKey(appId: UInt32, depotId: UInt32) -> Data {
        var body = ProtoWriter()
        body.putUInt32(depotId, field: 1)
        body.putUInt32(appId, field: 2)
        return body.data
    }

    public static func queryFiles(
        appId: UInt32,
        searchText: String,
        page: Int,
        pageSize: Int,
        language: Int32,
        queryType: Int32
    ) -> Data {
        var body = ProtoWriter()
        body.putUInt32(UInt32(max(queryType, 0)), field: 1)
        body.putUInt32(UInt32(max(page, 1)), field: 2)
        body.putUInt32(UInt32(max(pageSize, 1)), field: 3)
        body.putUInt32(appId, field: 5)
        body.putString(searchText, field: 11)
        body.putInt32(language, field: 33)
        body.putBool(true, field: 37)
        body.putBool(true, field: 22)
        body.putBool(true, field: 38)
        return body.data
    }
}
