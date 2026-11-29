import Foundation

// MARK: - Game library

public struct GameEntry: Codable, Identifiable, Hashable, Sendable {
    public var appId: UInt32
    public var name: String
    public var addedAt: Date

    public var id: UInt32 { appId }

    public init(appId: UInt32, name: String, addedAt: Date = Date()) {
        self.appId = appId
        self.name = name
        self.addedAt = addedAt
    }
}

// MARK: - Downloads

public struct DownloadRecord: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var appId: UInt32
    public var publishedFileId: UInt64
    public var title: String
    public var gameName: String
    public var state: String
    public var fraction: Double
    public var completedChunks: Int
    public var totalChunks: Int
    public var writtenBytes: Int64
    public var totalBytes: Int64
    public var directoryPath: String
    public var createdAt: Date
    public var updatedAt: Date
    public var errorMessage: String?

    public var isActive: Bool {
        ["queued", "resolving", "downloading", "extracting"].contains(state)
    }

    public var isFinished: Bool { state == "completed" }

    public var stateText: String {
        switch state {
        case "queued": return "排队中"
        case "resolving": return "解析中"
        case "downloading": return "下载中"
        case "extracting": return "组装中"
        case "completed": return "已完成"
        case "failed": return "失败"
        case "paused": return "已暂停"
        case "cancelled": return "已取消"
        default: return state
        }
    }

    public var fractionText: String {
        String(format: "%.0f%%", fraction * 100)
    }

    public var sizeText: String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: totalBytes > 0 ? totalBytes : writtenBytes)
    }

    public init(
        id: UUID = UUID(),
        appId: UInt32,
        publishedFileId: UInt64,
        title: String,
        gameName: String,
        state: String = DownloadState.queued.rawValue,
        fraction: Double = 0,
        completedChunks: Int = 0,
        totalChunks: Int = 0,
        writtenBytes: Int64 = 0,
        totalBytes: Int64 = 0,
        directoryPath: String,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        errorMessage: String? = nil
    ) {
        self.id = id
        self.appId = appId
        self.publishedFileId = publishedFileId
        self.title = title
        self.gameName = gameName
        self.state = state
        self.fraction = fraction
        self.completedChunks = completedChunks
        self.totalChunks = totalChunks
        self.writtenBytes = writtenBytes
        self.totalBytes = totalBytes
        self.directoryPath = directoryPath
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.errorMessage = errorMessage
    }
}

// MARK: - Settings

public struct AppSettings: Codable, Sendable {
    public var maxConcurrentChunks: Int = 4
    public var language: String = "schinese"
    public var keepAnonymousSession: Bool = true
    /// 使用 liquidass 注入的液态玻璃引擎；未装插件的设备自动回退内置玻璃。
    public var useLiquidAssGlass: Bool = false

    private enum CodingKeys: String, CodingKey {
        case maxConcurrentChunks
        case language
        case keepAnonymousSession
        case useLiquidAssGlass
    }

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        maxConcurrentChunks = (try? c.decodeIfPresent(Int.self, forKey: .maxConcurrentChunks)) ?? 4
        language = (try? c.decodeIfPresent(String.self, forKey: .language)) ?? "schinese"
        keepAnonymousSession = (try? c.decodeIfPresent(Bool.self, forKey: .keepAnonymousSession)) ?? true
        useLiquidAssGlass = (try? c.decodeIfPresent(Bool.self, forKey: .useLiquidAssGlass)) ?? false
    }
}

// MARK: - Account

public struct StoredAccount: Codable, Sendable {
    public var accountName: String
    public var steamId: UInt64
    public var refreshToken: String
    public var machineName: String

    public init(accountName: String, steamId: UInt64, refreshToken: String, machineName: String) {
        self.accountName = accountName
        self.steamId = steamId
        self.refreshToken = refreshToken
        self.machineName = machineName
    }

    public var session: SteamAccountSession {
        SteamAccountSession(
            accountName: accountName,
            steamId: steamId,
            refreshToken: refreshToken,
            machineName: machineName
        )
    }
}

// MARK: - Curated game list

public struct GameSuggestion: Identifiable, Hashable, Sendable {
    public var id: UInt32 { appId }
    public var appId: UInt32
    public var name: String

    public init(appId: UInt32, name: String) {
        self.appId = appId
        self.name = name
    }

    public static let popular: [GameSuggestion] = [
        .init(appId: 646570, name: "Slay the Spire 杀戮尖塔"),
        .init(appId: 294100, name: "RimWorld 环世界"),
        .init(appId: 4000, name: "Garry's Mod"),
        .init(appId: 255710, name: "Cities: Skylines 城市天际线"),
        .init(appId: 322330, name: "Don't Starve Together 饥荒联机"),
        .init(appId: 431960, name: "Wallpaper Engine 壁纸引擎"),
        .init(appId: 108600, name: "Project Zomboid 僵尸毁灭工程"),
        .init(appId: 602960, name: "Barotrauma 潜渊症"),
        .init(appId: 550, name: "Left 4 Dead 2"),
        .init(appId: 105600, name: "Terraria 泰拉瑞亚"),
    ]
}
