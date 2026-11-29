import Foundation
import WorkshopCore

enum LiveTests {
    /// Full end-to-end run: CM logon, item lookup, manifest request code,
    /// CDN transfer, manifest parsing and chunk assembly.
    static func run() async throws {
        let directory = SteamDirectoryClient()
        print("→ 获取 CM 节点")
        let servers = try await directory.loadCMServers()
        print("  节点数：\(servers.count)，首个：\(servers.first?.endpoint ?? "-")")

        print("→ 匿名登录 CM")
        let session = SteamCMSession(
            transportFactory: bridgeFactory(),
            logger: { print("  [cm] \($0)") }
        )
        let context = try await session.logonAnonymous(servers)
        print("  登录成功 cell=\(context.cellId) steamId=\(context.steamId)")

        let env = ProcessInfo.processInfo.environment
        let appId = UInt32(env["WOAD_APP"] ?? "646570") ?? 646570
        let publishedFileId = UInt64(env["WOAD_FILE"] ?? "3677098410") ?? 3677098410
        print("→ 通过 CM 解析工坊条目 \(publishedFileId)")
        let resolver = PublishedFileResolver()
        let detailsList = try await resolver.detailsViaCM(
            session: session,
            appId: appId,
            publishedFileIds: [publishedFileId]
        )
        guard let details = detailsList.first else {
            throw TestFailure("Steam 未返回条目详情")
        }
        print("  标题：\(details.title)")
        print("  类型：\(details.fileType) 大小：\(details.fileSize) hcontent=\(details.hcontentFile)")

        let item = try PublishedFileResolver.resolvedItem(from: details, fallbackAppId: appId)
        print("  解析结果：\(item.title)")

        print("→ 开始下载")
        let output = FileManager.default.temporaryDirectory
            .appendingPathComponent("workshop-live-\(publishedFileId)")
        try? FileManager.default.removeItem(at: output)

        let downloader = WorkshopDownloader(
            http: HTTPClient(),
            directory: directory,
            resolver: resolver,
            transportFactory: bridgeFactory()
        )
        let tracker = ProgressPrinter()
        let started = Date()
        try await downloader.download(
            request: WorkshopDownloadRequest(
                appId: appId,
                publishedFileId: publishedFileId,
                outputDirectory: output,
                maxConcurrentChunks: 4,
                preResolved: item
            )
        ) { event in
            switch event {
            case let .state(state):
                print("  [state] \(state.rawValue)")
            case let .progress(progress):
                tracker.report(progress)
            case let .log(line):
                print("  [log] \(line)")
            case let .fileCompleted(path, size, _):
                print("  [file] \(path) (\(size) bytes)")
            }
        }
        let elapsed = Date().timeIntervalSince(started)
        print("  下载完成，用时 \(String(format: "%.1f", elapsed))s")

        let enumerator = FileManager.default.enumerator(at: output, includingPropertiesForKeys: [.fileSizeKey])
        var fileCount = 0
        var totalSize = 0
        var samples: [String] = []
        while let url = enumerator?.nextObject() as? URL {
            let values = try url.resourceValues(forKeys: [.fileSizeKey])
            guard let size = values.fileSize else { continue }
            fileCount += 1
            totalSize += size
            if samples.count < 12 {
                let relative = url.path.replacingOccurrences(of: output.path, with: "")
                samples.append("\(relative) (\(size)B)")
            }
        }
        samples.forEach { print("  · \($0)") }
        print("  共 \(fileCount) 个文件，\(totalSize) 字节")
        await session.close()
        print("LIVE TEST PASSED")
    }

    /// Transport-only probe: CM handshake, anonymous logon, content servers.
    static func transport() async throws {
        let directory = SteamDirectoryClient()
        print("→ 获取 CM 节点")
        let servers = try await directory.loadCMServers()
        print("  节点数：\(servers.count)，首个：\(servers.first?.endpoint ?? "-")")

        let session = SteamCMSession(
            transportFactory: bridgeFactory(),
            logger: { print("  [cm] \($0)") }
        )
        let context = try await session.logonAnonymous(servers)
        print("  登录成功 cell=\(context.cellId) steamId=\(context.steamId)")

        let content = SteamContentClient(session: session, directory: directory)
        let cdn = try await content.contentServers()
        print("  content servers=\(cdn.count)")
        for server in cdn.prefix(5) {
            print("   · \(server.host) load=\(server.load) entries=\(server.numEntriesInClientList)")
        }
        await session.close()
        print("TRANSPORT TEST PASSED")
    }

    /// Lists workshop items for an app through the CM.
    static func browse() async throws {
        let appId = UInt32(ProcessInfo.processInfo.environment["WOAD_APP"] ?? "646570") ?? 646570
        let directory = SteamDirectoryClient()
        let servers = try await directory.loadCMServers()
        let session = SteamCMSession(
            transportFactory: bridgeFactory(),
            logger: { print("  [cm] \($0)") }
        )
        _ = try await session.logonAnonymous(servers)
        let resolver = PublishedFileResolver()
        var probe = ProtoWriter()
        probe.putUInt32(1, field: 1)
        probe.putUInt32(1, field: 2)
        probe.putUInt32(30, field: 3)
        probe.putUInt32(appId, field: 4)
        probe.putUInt32(appId, field: 5)
        probe.putBool(true, field: 37)
        let raw = try await session.callService(method: "PublishedFile.QueryFiles#1", request: probe.data, timeout: 30)
        print("响应字段：\(raw.fieldNumbers)，item0 字段：\(raw.repeatedMessages(2).first?.fieldNumbers ?? [])")
        let items = try await resolver.queryFilesViaCM(session: session, appId: appId)
        print("共 \(items.count) 条")
        for item in items {
            let mb = Double(item.fileSize) / 1024 / 1024
            print(String(format: "%12llu  type=%2d  %8.2f MB  %@", item.publishedFileId, item.fileType, mb, item.title))
        }
        await session.close()
    }

    private static func bridgeFactory() -> CmTransportFactory? {
        ProcessInfo.processInfo.environment["WOAD_BRIDGE"].map { _ in
            PlainTCPTransport.bridgeFactory()
        }
    }
}

private final class ProgressPrinter: @unchecked Sendable {
    private var lastPercent = -10

    func report(_ progress: DownloadProgress) {
        let fraction = Double(progress.fraction)
        let percent = Int(fraction * 100)
        guard percent >= lastPercent + 10 || fraction >= 1 else { return }
        lastPercent = percent
        print("  [progress] \(percent)% chunks \(progress.completedChunks)/\(progress.totalChunks) bytes \(progress.writtenBytes)/\(progress.totalBytes)")
    }
}
