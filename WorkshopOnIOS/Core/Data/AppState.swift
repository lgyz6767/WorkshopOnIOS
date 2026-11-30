import Foundation
import Combine

@MainActor
public final class AppState: ObservableObject {
    @Published public private(set) var games: [GameEntry]
    @Published public private(set) var downloads: [DownloadRecord]
    @Published public var settings: AppSettings {
        didSet { persist(settings, to: Self.settingsURL) }
    }
    @Published public private(set) var account: StoredAccount?
    @Published public private(set) var lastError: String?
    /// 实时下载速度（字节/秒），不持久化，翻页/重启后重新采样。
    @Published public private(set) var speeds: [UUID: Int64] = [:]
    /// 每个任务最近一条流程日志（不落盘）：下载卡上直接显示「卡在哪一步」。
    @Published public private(set) var downloadLogs: [UUID: String] = [:]

    public let service = WorkshopService()

    private var running: [UUID: Task<Void, Never>] = [:]
    private var speedSamples: [UUID: (bytes: Int64, at: Date)] = [:]
    private let downloadsURL = AppState.supportDirectory.appendingPathComponent("downloads.json")
    private static let settingsURL = AppState.supportDirectory.appendingPathComponent("settings.json")
    private static let gamesURL = AppState.supportDirectory.appendingPathComponent("games.json")
    private static let accountKey = "workshop.account"

    nonisolated public static var supportDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("WorkshopOnIOS", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    nonisolated public static var outputRoot: URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = documents.appendingPathComponent("Workshop", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    public init() {
        games = Self.load([GameEntry].self, from: AppState.gamesURL) ?? []
        downloads = Self.load([DownloadRecord].self, from: Station.downloadsPath) ?? []
        settings = Self.load(AppSettings.self, from: AppState.settingsURL) ?? AppSettings()
        account = Self.loadAccount()
        downloads.removeAll { $0.isActive }
    }

    // MARK: - Library

    public func addGame(appId: UInt32, name: String) {
        guard appId != 0 else { return }
        if let index = games.firstIndex(where: { $0.appId == appId }) {
            games[index].name = name
        } else {
            games.append(GameEntry(appId: appId, name: name))
        }
        games.sort { $0.addedAt < $1.addedAt }
        persist(games, to: AppState.gamesURL)
    }

    public func removeGame(_ game: GameEntry) {
        games.removeAll { $0.appId == game.appId }
        persist(games, to: AppState.gamesURL)
    }

    public func renaming(_ game: GameEntry, to name: String) {
        addGame(appId: game.appId, name: name)
    }

    // MARK: - Downloads

    @discardableResult
    public func startDownload(
        appId: UInt32,
        publishedFileId: UInt64,
        title: String,
        gameName: String,
        preResolved: ResolvedWorkshopItem? = nil
    ) -> DownloadRecord {
        let folder = Self.outputRoot
            .appendingPathComponent(PathSanitizer.folderName(gameName.isEmpty ? "App \(appId)" : gameName), isDirectory: true)
            .appendingPathComponent(PathSanitizer.folderName(title.isEmpty ? "\(publishedFileId)" : title), isDirectory: true)
        var record = DownloadRecord(
            appId: appId,
            publishedFileId: publishedFileId,
            title: title,
            gameName: gameName,
            directoryPath: folder.path
        )
        downloads.insert(record, at: 0)
        persist(downloads, to: downloadsURL)

        let downloader = WorkshopDownloader(
            http: HTTPClient(),
            directory: SteamDirectoryClient(),
            resolver: PublishedFileResolver(language: settings.language)
        )
        let request = WorkshopDownloadRequest(
            appId: appId,
            publishedFileId: publishedFileId,
            outputDirectory: folder,
            maxConcurrentChunks: max(1, settings.maxConcurrentChunks),
            account: account?.session,
            preResolved: preResolved
        )
        let recordID = record.id

        let task = Task { [weak self] in
            guard let self else { return }
            do {
                try await downloader.download(request: request) { event in
                    Task { @MainActor [weak self] in
                        self?.apply(event, to: recordID)
                    }
                }
            } catch {
                await MainActor.run {
                    self.finish(recordID, error: Self.describe(error))
                }
            }
        }
        running[recordID] = task
        record.state = DownloadState.queued.rawValue
        return record
    }

    public func cancelDownload(_ record: DownloadRecord) {
        running[record.id]?.cancel()
        running[record.id] = nil
        speedSamples[record.id] = nil
        speeds[record.id] = nil
        update(record.id) { item in
            item.state = DownloadState.cancelled.rawValue
            item.updatedAt = Date()
        }
    }

    public func removeDownload(_ record: DownloadRecord, deleteFiles: Bool) {
        running[record.id]?.cancel()
        running[record.id] = nil
        if deleteFiles {
            try? FileManager.default.removeItem(atPath: record.directoryPath)
        }
        downloads.removeAll { $0.id == record.id }
        persist(downloads, to: downloadsURL)
    }

    public func retryDownload(_ record: DownloadRecord) {
        removeDownload(record, deleteFiles: true)
        _ = startDownload(
            appId: record.appId,
            publishedFileId: record.publishedFileId,
            title: record.title,
            gameName: record.gameName
        )
    }

    public func fileList(for record: DownloadRecord) -> [(name: String, size: Int64)] {
        Self.listFiles(at: URL(fileURLWithPath: record.directoryPath))
    }

    public static func listFiles(at directory: URL) -> [(name: String, size: Int64)] {
        let keys: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey]
        guard let contents = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: keys) else {
            return []
        }
        return contents.map { url in
            let values = try? url.resourceValues(forKeys: Set(keys))
            return (url.lastPathComponent, Int64(values?.fileSize ?? 0))
        }.sorted { $0.name < $1.name }
    }

    // MARK: - Account

    public func saveAccount(_ account: StoredAccount) {
        self.account = account
        if let data = try? JSONEncoder().encode(account) {
            UserDefaults.standard.set(data, forKey: Self.accountKey)
        }
        Task { await service.close() }
    }

    public func signOut() {
        account = nil
        UserDefaults.standard.removeObject(forKey: Self.accountKey)
        Task { await service.close() }
    }

    private static func loadAccount() -> StoredAccount? {
        guard let data = UserDefaults.standard.data(forKey: accountKey) else { return nil }
        return try? JSONDecoder().decode(StoredAccount.self, from: data)
    }

    // MARK: - Event plumbing

    private func apply(_ event: DownloadEvent, to id: UUID) {
        update(id) { record in
            switch event {
            case let .state(state):
                record.state = state.rawValue
                if state == .completed {
                    record.fraction = 1
                    downloadLogs[id] = nil
                    speedSamples[id] = nil
                    speeds[id] = nil
                } else if state == .failed {
                    speedSamples[id] = nil
                    speeds[id] = nil
                }
            case let .progress(progress):
                record.fraction = Double(progress.fraction)
                record.completedChunks = progress.completedChunks
                record.totalChunks = progress.totalChunks
                record.writtenBytes = progress.writtenBytes
                record.totalBytes = progress.totalBytes
                record.state = DownloadState.downloading.rawValue
                updateSpeed(id, bytes: progress.writtenBytes)
            case let .log(line):
                record.errorMessage = nil
                downloadLogs[id] = line
            case .fileCompleted:
                break
            }
            record.updatedAt = Date()
        }
    }

    private func updateSpeed(_ id: UUID, bytes: Int64) {
        let now = Date()
        guard let last = speedSamples[id] else {
            speedSamples[id] = (bytes, now)
            return
        }
        let elapsed = now.timeIntervalSince(last.at)
        guard elapsed >= 0.4 else { return }
        let delta = Double(bytes - last.bytes)
        speedSamples[id] = (bytes, now)
        guard delta >= 0 else { return }
        let instant = delta / elapsed
        let previous = Double(speeds[id] ?? 0)
        // 指数平滑，避免区块并发导致数字乱跳。
        let smoothed = previous > 0 ? previous * 0.55 + instant * 0.45 : instant
        speeds[id] = Int64(max(0, smoothed))
    }

    public func speedText(for id: UUID) -> String? {
        guard let speed = speeds[id], speed > 0 else { return nil }
        return ByteText.format(speed) + "/s"
    }

    private func finish(_ id: UUID, error: String) {
        running[id] = nil
        speedSamples[id] = nil
        speeds[id] = nil
        update(id) { record in
            record.state = DownloadState.failed.rawValue
            record.errorMessage = error
            record.updatedAt = Date()
        }
    }

    private func update(_ id: UUID, mutate: (inout DownloadRecord) -> Void) {
        guard let index = downloads.firstIndex(where: { $0.id == id }) else { return }
        mutate(&downloads[index])
        persist(downloads, to: downloadsURL)
    }

    // MARK: - Persistence helpers

    private func persist<T: Encodable>(_ value: T, to url: URL) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        try? data.write(to: url, options: .atomic)
    }

    private static func load<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private static func describe(_ error: Error) -> String {
        if let workshop = error as? WorkshopError {
            switch workshop {
            case let .download(message): return message
            case let .chunk(message): return message
            case let .checksum(message): return message
            case let .invalidManifest(message): return "工坊清单无效：\(message)"
            case let .manifestMalformed(message): return "清单格式异常：\(message)"
            case let .unsupportedFileType(type): return "不支持的文件类型：\(type)"
            case .collectionNotSupported: return "合集条目需要逐个订阅，暂不支持直接下载"
            case .invalidDepotKey: return "Depot 密钥无效"
            case .manifestNameDecryption: return "清单文件名解密失败"
            case .cancelled: return "已取消"
            }
        }
        return error.localizedDescription
    }
}

/// Small namespace used to keep the stored file layout in one place.
private enum Station {
    static var downloadsPath: URL {
        AppState.supportDirectory.appendingPathComponent("downloads.json")
    }
}
