import Foundation

public enum WorkshopError: Error, LocalizedError, Sendable {
    case invalidManifest(String)
    case manifestMalformed(String)
    case invalidDepotKey
    case manifestNameDecryption
    case chunk(String)
    case checksum(String)
    case download(String)
    case unsupportedFileType(Int)
    case collectionNotSupported
    case cancelled

    public var errorDescription: String? {
        switch self {
        case let .invalidManifest(detail): return "工坊清单无效：\(detail)"
        case let .manifestMalformed(detail): return "清单格式异常：\(detail)"
        case .invalidDepotKey: return "Depot 密钥必须是 32 字节"
        case .manifestNameDecryption: return "清单文件名解密失败"
        case let .chunk(detail): return "区块下载失败：\(detail)"
        case let .checksum(detail): return "校验失败：\(detail)"
        case let .download(detail): return "下载失败：\(detail)"
        case let .unsupportedFileType(type): return "不支持的工坊条目类型：\(type)"
        case .collectionNotSupported: return "暂不支持合集（Collection）下载"
        case .cancelled: return "已取消"
        }
    }
}

/// Item resolved from Steam's published-file metadata.
public enum ResolvedWorkshopItem: Sendable {
    case directURL(fileName: String, fileURL: String, size: Int64?, title: String)
    case ugc(manifestId: UInt64, depotId: UInt32, title: String)

    public var title: String {
        switch self {
        case let .directURL(_, _, _, title): return title
        case let .ugc(_, _, title): return title
        }
    }
}

public struct PublishedFileDetails: Sendable {
    public let publishedFileId: UInt64
    public let appId: UInt32
    public let title: String
    public let description: String
    public let previewUrl: String
    public let fileName: String
    public let fileURL: String?
    public let fileSize: Int64
    public let fileType: Int
    public let hcontentFile: UInt64
    public let consumerAppId: UInt32
    public let creator: UInt64
    public let timeCreated: Int64
    public let timeUpdated: Int64
    public let subscriptions: Int
    public let lifetimeSubscriptions: Int
    public let views: Int
    public let favorited: Int
}

public enum DownloadState: String, Codable, Sendable {
    case queued
    case resolving
    case downloading
    case extracting
    case completed
    case failed
    case paused
    case cancelled
}

public struct DownloadProgress: Sendable, Equatable {
    public var writtenBytes: Int64
    public var totalBytes: Int64
    public var completedChunks: Int
    public var totalChunks: Int
    public var completedFiles: Int
    public var totalFiles: Int

    public init(
        writtenBytes: Int64 = 0,
        totalBytes: Int64 = 0,
        completedChunks: Int = 0,
        totalChunks: Int = 0,
        completedFiles: Int = 0,
        totalFiles: Int = 0
    ) {
        self.writtenBytes = writtenBytes
        self.totalBytes = totalBytes
        self.completedChunks = completedChunks
        self.totalChunks = totalChunks
        self.completedFiles = completedFiles
        self.totalFiles = totalFiles
    }

    public var fraction: Double {
        guard totalBytes > 0 else { return 0 }
        return min(1, max(0, Double(writtenBytes) / Double(totalBytes)))
    }
}

public enum DownloadEvent: Sendable {
    case state(DownloadState)
    case progress(DownloadProgress)
    case fileCompleted(relativePath: String, size: Int64, modified: Date)
    case log(String)
}

public struct WorkshopDownloadRequest: Sendable {
    public let appId: UInt32
    public let publishedFileId: UInt64
    public let outputDirectory: URL
    public let maxConcurrentChunks: Int
    public let account: SteamAccountSession?
    /// Item metadata already fetched by the caller (for example through
    /// `PublishedFile.GetDetails` over CM). When present the downloader skips
    /// the WebAPI lookup.
    public let preResolved: ResolvedWorkshopItem?

    public init(
        appId: UInt32,
        publishedFileId: UInt64,
        outputDirectory: URL,
        maxConcurrentChunks: Int = 4,
        account: SteamAccountSession? = nil,
        preResolved: ResolvedWorkshopItem? = nil
    ) {
        self.appId = appId
        self.publishedFileId = publishedFileId
        self.outputDirectory = outputDirectory
        self.maxConcurrentChunks = maxConcurrentChunks
        self.account = account
        self.preResolved = preResolved
    }
}
