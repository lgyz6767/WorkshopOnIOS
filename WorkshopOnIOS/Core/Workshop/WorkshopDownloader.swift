import Foundation

actor AsyncSemaphore {
    private var available: Int
    private var waiters: [CheckedContinuation<Void, Never>] = []

    init(_ value: Int) {
        self.available = max(value, 1)
    }

    func wait() async {
        if available > 0 {
            available -= 1
            return
        }
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
    }

    func signal() {
        if let waiter = waiters.first {
            waiters.removeFirst()
            waiter.resume()
        } else {
            available += 1
        }
    }
}

final class ProgressTracker: @unchecked Sendable {
    private let lock = NSLock()
    private var writtenBytes: Int64 = 0
    private var completedChunks = 0
    private var completedFiles = 0
    private let totalBytes: Int64
    private let totalChunks: Int
    private let totalFiles: Int
    private let emit: @Sendable (DownloadEvent) -> Void

    init(
        totalBytes: Int64,
        totalChunks: Int,
        totalFiles: Int,
        emit: @escaping @Sendable (DownloadEvent) -> Void
    ) {
        self.totalBytes = totalBytes
        self.totalChunks = totalChunks
        self.totalFiles = totalFiles
        self.emit = emit
    }

    func addChunk(bytes: Int64) {
        lock.lock()
        writtenBytes += bytes
        completedChunks += 1
        let snapshot = DownloadProgress(
            writtenBytes: writtenBytes,
            totalBytes: totalBytes,
            completedChunks: completedChunks,
            totalChunks: totalChunks,
            completedFiles: completedFiles,
            totalFiles: totalFiles
        )
        lock.unlock()
        emit(.progress(snapshot))
    }

    func completeFile() {
        lock.lock()
        completedFiles += 1
        let snapshot = DownloadProgress(
            writtenBytes: totalBytes,
            totalBytes: totalBytes,
            completedChunks: totalChunks,
            totalChunks: totalChunks,
            completedFiles: completedFiles,
            totalFiles: totalFiles
        )
        lock.unlock()
        emit(.progress(snapshot))
    }
}

final class TokenCache: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: String] = [:]

    func value(for key: String) -> String? {
        lock.lock()
        defer { lock.unlock() }
        return values[key]
    }

    func store(_ value: String, for key: String) {
        lock.lock()
        values[key] = value
        lock.unlock()
    }
}

public final class WorkshopDownloader: @unchecked Sendable {
    private let http: HTTPClient
    private let directory: SteamDirectoryClient
    private let resolver: PublishedFileResolver
    private let transportFactory: CmTransportFactory?

    public init(
        http: HTTPClient = HTTPClient(),
        directory: SteamDirectoryClient = SteamDirectoryClient(),
        resolver: PublishedFileResolver = PublishedFileResolver(),
        transportFactory: CmTransportFactory? = nil
    ) {
        self.http = http
        self.directory = directory
        self.resolver = resolver
        self.transportFactory = transportFactory
    }

    public func download(
        request: WorkshopDownloadRequest,
        emit: @escaping @Sendable (DownloadEvent) -> Void
    ) async throws {
        emit(.state(.resolving))
        let item: ResolvedWorkshopItem
        if let preResolved = request.preResolved {
            item = preResolved
        } else {
            let details = try await resolver.resolve(appId: request.appId, publishedFileId: request.publishedFileId)
            item = try PublishedFileResolver.resolvedItem(from: details, fallbackAppId: request.appId)
        }
        emit(.log("解析完成：\(item.title)"))

        try FileManager.default.createDirectory(at: request.outputDirectory, withIntermediateDirectories: true)

        switch item {
        case let .directURL(fileName, fileURL, _, _):
            try await downloadDirect(fileName: fileName, fileURL: fileURL, request: request, emit: emit)
        case let .ugc(manifestId, depotId, _):
            try await downloadUGC(
                request: request,
                manifestId: manifestId,
                depotId: depotId,
                itemTitle: item.title,
                emit: emit
            )
        }
    }

    // MARK: - Direct file URL

    private func downloadDirect(
        fileName: String,
        fileURL: String,
        request: WorkshopDownloadRequest,
        emit: @escaping @Sendable (DownloadEvent) -> Void
    ) async throws {
        guard let url = URL(string: fileURL) else {
            throw WorkshopError.download("file_url 非法")
        }
        emit(.state(.downloading))
        let data = try await http.get(url)
        let safeName = PathSanitizer.fileName(fileName.isEmpty ? "\(request.publishedFileId).bin" : fileName)
        let target = request.outputDirectory.appendingPathComponent(safeName)
        try data.write(to: target, options: .atomic)
        emit(.fileCompleted(relativePath: safeName, size: Int64(data.count), modified: Date()))
        emit(.state(.completed))
    }

    // MARK: - UGC manifest

    private func downloadUGC(
        request: WorkshopDownloadRequest,
        manifestId: UInt64,
        depotId: UInt32,
        itemTitle: String,
        emit: @escaping @Sendable (DownloadEvent) -> Void
    ) async throws {
        emit(.log("加载 Steam CM 节点"))
        let cmServers = try await directory.loadCMServers()
        emit(.log("获取到 \(cmServers.count) 个 CM 节点"))

        let session = SteamCMSession(
            transportFactory: transportFactory,
            logger: { line in emit(.log(line)) }
        )
        var connected = false
        do {
            if let account = request.account {
                _ = try await session.logon(cmServers, account: account)
            } else {
                _ = try await session.logonAnonymous(cmServers)
            }
            connected = true
        } catch {
            emit(.log("Steam CM 连接失败：\(error.localizedDescription)"))
            emit(.log("没有 CM 就取不到 Depot 密钥与 Manifest 请求码，私有/加密内容会下载失败；请开启加速器后重试"))
        }
        defer { Task { await session.close() } }

        let contentClient = SteamContentClient(session: session, directory: directory)

        var manifestRequestCode: UInt64 = 0
        if connected {
            do {
                manifestRequestCode = try await contentClient.manifestRequestCode(
                    appId: request.appId,
                    depotId: depotId,
                    manifestId: manifestId
                )
                emit(.log("Manifest request code = \(manifestRequestCode)"))
            } catch {
                emit(.log("无法获取 manifest request code：\(error.localizedDescription)"))
            }
        }

        var contentServers: [CdnServer] = []
        if connected {
            contentServers = (try? await contentClient.contentServers()) ?? []
        }
        if contentServers.isEmpty {
            contentServers = try await directory.loadContentServers()
        }
        guard !contentServers.isEmpty else {
            throw WorkshopError.download("没有可用的 SteamPipe 内容服务器")
        }

        let transport = SteamCdnTransport(http: http)
        let pool = transport.buildServerPool(appId: request.appId, contentServers: contentServers)
        guard !pool.downloadServers.isEmpty else {
            throw WorkshopError.download("没有可用于 AppID \(request.appId) 的 CDN 下载节点")
        }
        emit(.log("CDN 节点 \(pool.downloadServers.distinctCount(by: \.host)) 个"))

        var depotKey: Data?
        if connected {
            depotKey = try? await session.requestDepotDecryptionKey(appId: request.appId, depotId: depotId)
            if depotKey != nil {
                emit(.log("已加载 Depot 密钥（depot \(depotId)）"))
            }
        }

        let tokenCache = TokenCache()
        let authResolver: @Sendable (String) async throws -> String = { host in
            if let cached = tokenCache.value(for: host) { return cached }
            let token = try await contentClient.cdnAuthToken(appId: request.appId, depotId: depotId, host: host)
            tokenCache.store(token.token, for: host)
            return token.token
        }

        let manifest = try await downloadManifest(
            depotId: depotId,
            manifestId: manifestId,
            manifestRequestCode: manifestRequestCode,
            pool: pool,
            transport: transport,
            authResolver: authResolver,
            emit: emit
        )

        var prepared = manifest
        if manifest.filenamesEncrypted {
            if let depotKey {
                do {
                    prepared = try manifest.decryptFilenames(depotKey: depotKey)
                    emit(.log("已使用 Depot 密钥解密清单文件名"))
                } catch {
                    emit(.log("清单文件名解密失败，继续使用编码名：\(error.localizedDescription)"))
                }
            } else {
                emit(.log("清单文件名已加密，但缺少 Depot 密钥，继续使用编码名"))
            }
        }

        emit(.state(.downloading))
        let chunks = prepared.uniqueChunks()
        let totalBytes = chunks.reduce(Int64(0)) { $0 + Int64($1.uncompressedLength) }
        let totalFiles = prepared.files.filter { ($0.linkTarget ?? "").isEmpty }.count
        emit(.log("清单 \(prepared.manifestId)：\(prepared.files.count) 个文件，\(chunks.count) 个区块"))

        let stageDir = request.outputDirectory.appendingPathComponent(".chunks", isDirectory: true)
        try FileManager.default.createDirectory(at: stageDir, withIntermediateDirectories: true)
        let tracker = ProgressTracker(totalBytes: totalBytes, totalChunks: chunks.count, totalFiles: totalFiles, emit: emit)
        emit(.progress(DownloadProgress(totalBytes: totalBytes, totalChunks: chunks.count, totalFiles: totalFiles)))

        try await cacheChunks(
            chunks: chunks,
            depotId: depotId,
            appId: request.appId,
            pool: pool,
            transport: transport,
            authResolver: authResolver,
            depotKey: depotKey,
            stageDir: stageDir,
            concurrency: request.maxConcurrentChunks,
            tracker: tracker,
            emit: emit
        )

        emit(.state(.extracting))
        try await assembleFiles(
            manifest: prepared,
            outputDirectory: request.outputDirectory,
            stageDir: stageDir,
            tracker: tracker,
            emit: emit
        )

        try? FileManager.default.removeItem(at: stageDir)
        emit(.state(.completed))
    }

    private func downloadManifest(
        depotId: UInt32,
        manifestId: UInt64,
        manifestRequestCode: UInt64,
        pool: SteamCdnServerPool,
        transport: SteamCdnTransport,
        authResolver: @escaping @Sendable (String) async throws -> String,
        emit: @escaping @Sendable (DownloadEvent) -> Void
    ) async throws -> DepotManifest {
        var lastError: Error?
        for server in pool.downloadServers {
            do {
                emit(.log("尝试从 \(server.host) 下载清单"))
                var path = "depot/\(depotId)/manifest/\(manifestId)/5"
                if manifestRequestCode > 0 {
                    path += "/\(manifestRequestCode)"
                }
                let bytes = try await transport.requestBytes(
                    server: server,
                    path: path,
                    query: nil,
                    proxyServer: pool.proxyServer,
                    resolveAuthToken: authResolver
                )
                let manifestBytes = try ZipArchive.extractFirstEntry(bytes)
                return try DepotManifestParser.parse(manifestBytes)
            } catch {
                lastError = error
                emit(.log("从 \(server.host) 下载清单失败：\(error.localizedDescription)"))
            }
        }
        throw WorkshopError.download(lastError?.localizedDescription ?? "无法下载 UGC 清单")
    }

    private func cacheChunks(
        chunks: [ManifestChunk],
        depotId: UInt32,
        appId: UInt32,
        pool: SteamCdnServerPool,
        transport: SteamCdnTransport,
        authResolver: @escaping @Sendable (String) async throws -> String,
        depotKey: Data?,
        stageDir: URL,
        concurrency: Int,
        tracker: ProgressTracker,
        emit: @escaping @Sendable (DownloadEvent) -> Void
    ) async throws {
        let semaphore = AsyncSemaphore(concurrency)
        try await withThrowingTaskGroup(of: Void.self) { group in
            for chunk in chunks {
                group.addTask {
                    try await semaphore.wait()
                    defer { Task { await semaphore.signal() } }
                    try Task.checkCancellation()

                    let stagingURL = stageDir.appendingPathComponent("\(chunk.idHex).chunk")
                    if let existing = try? Data(contentsOf: stagingURL),
                       existing.count == chunk.uncompressedLength,
                       Adler32.checksum(existing) == chunk.checksum {
                        tracker.addChunk(bytes: Int64(existing.count))
                        return
                    }

                    let processed = try await self.downloadChunkWithRetries(
                        chunk: chunk,
                        depotId: depotId,
                        pool: pool,
                        transport: transport,
                        authResolver: authResolver,
                        depotKey: depotKey,
                        emit: emit
                    )
                    try processed.write(to: stagingURL, options: .atomic)
                    tracker.addChunk(bytes: Int64(processed.count))
                }
            }
            try await group.waitForAll()
        }
    }

    private func downloadChunkWithRetries(
        chunk: ManifestChunk,
        depotId: UInt32,
        pool: SteamCdnServerPool,
        transport: SteamCdnTransport,
        authResolver: @escaping @Sendable (String) async throws -> String,
        depotKey: Data?,
        emit: @escaping @Sendable (DownloadEvent) -> Void
    ) async throws -> Data {
        var lastError: Error?
        for attempt in 1 ... 3 {
            for server in rotate(pool.downloadServers, offset: attempt - 1) {
                do {
                    let raw = try await transport.requestBytes(
                        server: server,
                        path: "depot/\(depotId)/chunk/\(chunk.idHex)",
                        query: nil,
                        proxyServer: pool.proxyServer,
                        resolveAuthToken: authResolver
                    )
                    return try ChunkProcessor.process(raw: raw, chunk: chunk, depotKey: depotKey)
                } catch {
                    if error is CancellationError { throw error }
                    lastError = error
                    emit(.log("区块 \(chunk.idHex) 从 \(server.host) 下载失败：\(error.localizedDescription)"))
                }
            }
            if attempt < 3 {
                try await Task.sleep(nanoseconds: UInt64(attempt) * 750_000_000)
            }
        }
        throw WorkshopError.chunk(lastError?.localizedDescription ?? "未知错误")
    }

    private func assembleFiles(
        manifest: DepotManifest,
        outputDirectory: URL,
        stageDir: URL,
        tracker: ProgressTracker,
        emit: @escaping @Sendable (DownloadEvent) -> Void
    ) async throws {
        for file in manifest.files {
            try Task.checkCancellation()
            if let linkTarget = file.linkTarget, !linkTarget.isEmpty {
                emit(.log("跳过符号链接条目 \(file.path) -> \(linkTarget)"))
                continue
            }
            let relative = PathSanitizer.relativePath(file.path)
            if relative.isEmpty || relative.hasSuffix("/") {
                let directory = outputDirectory.appendingPathComponent(relative, isDirectory: true)
                try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                continue
            }

            let target = outputDirectory.appendingPathComponent(relative)
            try FileManager.default.createDirectory(
                at: target.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )

            let existing = try? Data(contentsOf: target)
            let reuse = existing.map { data -> Bool in
                data.count == Int(file.size) && (file.shaContent.isEmpty || SHA1.hash(data) == file.shaContent)
            } ?? false

            if !reuse {
                guard FileManager.default.createFile(atPath: target.path, contents: nil) else {
                    throw WorkshopError.download("无法创建文件 \(relative)")
                }
                let handle = try FileHandle(forWritingTo: target)
                defer { try? handle.close() }
                for chunk in file.chunks {
                    let chunkURL = stageDir.appendingPathComponent("\(chunk.idHex).chunk")
                    let chunkData = try Data(contentsOf: chunkURL)
                    try handle.seek(toOffset: UInt64(chunk.offset))
                    try handle.write(contentsOf: chunkData)
                }
                try handle.truncate(atOffset: UInt64(file.size))
            }

            emit(.fileCompleted(
                relativePath: relative,
                size: Int64(file.size),
                modified: Date()
            ))
            tracker.completeFile()
        }
    }

    private func rotate(_ servers: [CdnServer], offset: Int) -> [CdnServer] {
        guard !servers.isEmpty else { return [] }
        return (0 ..< servers.count).map { servers[($0 + offset) % servers.count] }
    }
}

enum PathSanitizer {
    static func relativePath(_ raw: String) -> String {
        var path = raw.replacingOccurrences(of: "\\", with: "/")
        path = path.trimmingCharacters(in: CharacterSet(charactersIn: "\u{0}"))
        while path.hasPrefix("/") { path.removeFirst() }
        var components: [String] = []
        for component in path.split(separator: "/", omittingEmptySubsequences: false) {
            let piece = String(component)
            if piece.isEmpty || piece == "." { continue }
            if piece == ".." { continue }
            components.append(piece)
        }
        return components.joined(separator: "/")
    }

    static func folderName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleaned = trimmed
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "\\", with: "_")
            .replacingOccurrences(of: ":", with: "_")
        return cleaned.isEmpty ? "Untitled" : String(cleaned.prefix(80))
    }

    static func fileName(_ raw: String) -> String {
        let name = (raw as NSString).lastPathComponent
        let cleaned = name.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: ":", with: "_")
        return cleaned.isEmpty ? "download.bin" : cleaned
    }
}

extension Array where Element: Hashable {
    func distinctCount<T: Hashable>(by keyPath: KeyPath<Element, T>) -> Int {
        Set(map { $0[keyPath: keyPath] }).count
    }
}
