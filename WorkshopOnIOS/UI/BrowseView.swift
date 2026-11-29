import SwiftUI

struct BrowseView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var colorScheme

    let game: GameEntry
    let onOpenDetail: (PublishedFileDetails) -> Void

    @State private var items: [PublishedFileDetails] = []
    @State private var page: UInt32 = 1
    @State private var query = ""
    @State private var loading = false
    @State private var errorText: String?
    @State private var didLoad = false

    private var p: Palette { Palette(colorScheme) }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                summaryCard

                if let errorText {
                    MessageBanner(p: p, text: errorText, error: true)
                }

                if items.isEmpty && loading {
                    loadingCard
                } else if items.isEmpty {
                    CenteredPanel(
                        p: p,
                        title: query.isEmpty ? "没有可显示的模组" : "没有找到结果",
                        message: errorText ?? (query.isEmpty ? "这个游戏当前没有抓取到公开模组。" : "换个关键词再试试。"),
                        action: "重新加载",
                        onAction: { Task { await reload() } }
                    )
                } else {
                    SectionHeading(
                        p,
                        title: "工坊模组",
                        subtitle: query.isEmpty ? "浏览当前游戏的公开创意工坊条目。" : "当前搜索：\(query)"
                    )
                    .padding(.horizontal, 4)

                    ForEach(items, id: \.publishedFileId) { item in
                        ModRowCard(
                            p: p,
                            item: item,
                            state: state(for: item),
                            progress: progress(for: item),
                            onOpen: { onOpenDetail(item) },
                            onDownload: { download(item) }
                        )
                    }

                    if loading {
                        loadingCard
                    } else if hasMore {
                        SecondaryButton(p, title: "加载更多", icon: "arrow.down") {
                            Task { await loadMore() }
                        }
                    }
                }
            }
            .frame(width: Layout.contentWidth, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.top, 84)
            .padding(.bottom, 100)
        }
        .onAppear {
            guard !didLoad else { return }
            didLoad = true
            Task { await reload() }
        }
    }

    // MARK: - 顶部摘要

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(game.name)
                .font(.system(size: 22, weight: .semibold))
                .foregroundColor(p.onSurface)
            Text("这个游戏支持 Steam 创意工坊。")
                .font(.system(size: 14))
                .foregroundColor(p.onSurfaceVariant)

            HStack(spacing: 8) {
                MetricPill(p, text: "\(game.appId)", icon: "square.grid.2x2")
                MetricPill(p, text: "已加载 \(items.count) 个模组", icon: "shippingbox")
                if !query.isEmpty {
                    MetricPill(p, text: "搜索中", icon: "magnifyingglass")
                }
            }

            RemoteImage(url: .steamHeader(appId: game.appId), height: 188)
                .clipShape(RoundedRectangle(cornerRadius: Metric.medium, style: .continuous))

            HStack(spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14))
                        .foregroundColor(p.onSurfaceVariant)
                    TextField("搜索模组", text: $query)
                        .font(.system(size: 14))
                        .foregroundColor(p.onSurface)
                        .submitLabel(.search)
                        .onSubmit { Task { await reload() } }
                }
                .padding(.horizontal, 14)
                .frame(height: 48)
                .background(GlassBackdrop(cornerRadius: 24, tint: p.surface, tintAlpha: p.dark ? 0.2 : 0.16))
                .overlay(Capsule().stroke(p.glassBorder, lineWidth: 1))
                .clipShape(Capsule())

                GlassIconButton(p: p, icon: "magnifyingglass", size: 48) {
                    Task { await reload() }
                }
            }
        }
        .panel(p)
    }

    private var loadingCard: some View {
        HStack(spacing: 12) {
            ProgressView()
            Text("正在加载创意工坊列表…")
                .font(.system(size: 14))
                .foregroundColor(p.onSurfaceVariant)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(p)
    }

    // MARK: - 状态

    private func record(for item: PublishedFileDetails) -> DownloadRecord? {
        app.downloads.first {
            $0.appId == game.appId && $0.publishedFileId == item.publishedFileId
        }
    }

    private func state(for item: PublishedFileDetails) -> ModVisualState {
        guard let record = record(for: item) else { return .idle }
        if record.isActive { return .active }
        if record.isFinished { return .installed }
        return .idle
    }

    private func progress(for item: PublishedFileDetails) -> Double {
        record(for: item)?.fraction ?? 0
    }

    private var hasMore: Bool {
        items.count >= Int(page) * 30
    }

    // MARK: - 网络

    private func reload() async {
        guard !loading else { return }
        loading = true
        errorText = nil
        do {
            let result = try await app.service.browse(
                appId: game.appId,
                page: 1,
                searchText: query.isEmpty ? nil : query,
                account: app.account
            )
            items = result
            page = 1
        } catch {
            errorText = describe(error)
        }
        loading = false
    }

    private func loadMore() async {
        guard !loading else { return }
        loading = true
        let next = page + 1
        do {
            let result = try await app.service.browse(
                appId: game.appId,
                page: next,
                searchText: query.isEmpty ? nil : query,
                account: app.account
            )
            items.append(contentsOf: result)
            page = next
        } catch {
            errorText = describe(error)
        }
        loading = false
    }

    private func download(_ item: PublishedFileDetails) {
        do {
            let resolved = try PublishedFileResolver.resolvedItem(from: item, fallbackAppId: game.appId)
            app.startDownload(
                appId: game.appId,
                publishedFileId: item.publishedFileId,
                title: item.title,
                gameName: game.name,
                preResolved: resolved
            )
        } catch {
            errorText = describe(error)
        }
    }

    private func describe(_ error: Error) -> String {
        if let error = error as? WorkshopError, let text = error.errorDescription {
            return text
        }
        return error.localizedDescription
    }
}

enum ModVisualState {
    case idle
    case active
    case installed
}

struct ModRowCard: View {
    let p: Palette
    let item: PublishedFileDetails
    let state: ModVisualState
    let progress: Double
    let onOpen: () -> Void
    let onDownload: () -> Void

    private var title: String {
        item.title.isEmpty ? "#\(item.publishedFileId)" : item.title
    }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            RemoteImage(url: .steamPreview(path: item.previewUrl), height: 104)
                .frame(width: 104, height: 104)
                .clipShape(RoundedRectangle(cornerRadius: Metric.medium, style: .continuous))

            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(p.onSurface)
                    .lineLimit(2)
                Text("条目 \(item.publishedFileId)")
                    .font(.system(size: 12))
                    .foregroundColor(p.onSurfaceVariant)
                    .lineLimit(1)
                MetricPill(p, text: ByteText.format(item.fileSize), icon: "internaldrive")
                if !item.description.isEmpty {
                    Text(plain(item.description))
                        .font(.system(size: 12))
                        .foregroundColor(p.onSurfaceVariant)
                        .lineLimit(3)
                }
            }

            Spacer(minLength: 0)

            downloadButton
        }
        .panel(p)
        .onTapGesture(perform: onOpen)
    }

    private var downloadButton: some View {
        Button(action: onDownload) {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(p.onSurface)
                if state == .active {
                    ZStack(alignment: .leading) {
                        Capsule().fill(p.onSurface.opacity(0.18)).frame(width: 36, height: 3)
                        Capsule().fill(p.primary).frame(width: 36 * CGFloat(min(max(progress, 0), 1)), height: 3)
                    }
                }
            }
            .frame(width: 42, height: 42)
            .background(GlassBackdrop(cornerRadius: 21, tint: p.surface, tintAlpha: p.dark ? 0.24 : 0.18))
            .overlay(Circle().stroke(p.glassBorder, lineWidth: 1))
            .clipShape(Circle())
        }
        .buttonStyle(PlainButtonStyle())
        .disabled(state != .idle)
    }

    private var symbol: String {
        switch state {
        case .idle: return "arrow.down"
        case .active: return "pause"
        case .installed: return "checkmark"
        }
    }

    private func plain(_ text: String) -> String {
        var value = text
        for tag in ["[b]", "[/b]", "[i]", "[/i]", "[url]", "[/url]", "[h1]", "[/h1]", "[list]", "[/list]", "[*]"] {
            value = value.replacingOccurrences(of: tag, with: "")
        }
        if let range = value.range(of: "[img]") {
            value = String(value[value.startIndex ..< range.lowerBound])
        }
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
