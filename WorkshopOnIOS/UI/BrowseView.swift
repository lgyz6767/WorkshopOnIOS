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
    @State private var infoText: String?
    @State private var didLoad = false
    @State private var reloadToken = 0
    @State private var searchDebounce: DispatchWorkItem?
    @State private var listCap = 90
    @State private var hasNextPage = true
    @State private var waited = 0
    @State private var sort: BrowseSort = .trend
    @State private var range: BrowseRange = .week

    private var p: Palette { Palette(colorScheme) }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                summaryCard

                if let errorText {
                    MessageBanner(p: p, text: errorText, error: true)
                }

                if app.account == nil {
                    guestNotice
                }

                if items.isEmpty && loading {
                    loadingCard
                } else if items.isEmpty {
                    CenteredPanel(
                        p: p,
                        title: query.isEmpty ? "没有可显示的模组" : "没有找到结果",
                        message: errorText ?? infoText ?? (query.isEmpty ? "这个游戏当前没有抓取到公开模组。" : "换个关键词再试试。"),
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

                    ForEach(Array(items.enumerated()), id: \.element.publishedFileId) { index, item in
                        ModRowCard(
                            p: p,
                            item: item,
                            state: state(for: item),
                            progress: progress(for: item),
                            onOpen: { onOpenDetail(item) },
                            onDownload: { download(item) }
                        )
                        .onAppear {
                            // 滚到接近底部才继续拉下一页，离开屏幕的卡片不保留 —— 长列表不再整段渲染。
                            if index >= items.count - 4, hasMore, !loading {
                                Task { await loadMore() }
                            }
                        }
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
                        .onChange(of: query) { _ in scheduleSearch() }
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

            sortSection
        }
        .panel(p)
    }

    private var guestNotice: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("当前处于未登录状态")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(p.onSurface)
            Text("只能看到公开的搜索结果，部分内容可能不出现；部分模组需要登录已购买该游戏的 Steam 账号后才能下载。")
                .font(.system(size: 12))
                .foregroundColor(p.onSurfaceVariant)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(p, simple: true)
    }

    // MARK: - 排序与范围

    private var sortSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("排序方式")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(p.onSurface)

            // 两行固定分组，和安卓原版换行位置一致（3 + 1）。
            chipRow([.trend, .mostrecent, .lastupdated])
            chipRow([.subscriptions])

            if sort.supportsRange {
                Text("热门范围")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(p.onSurface)
                    .padding(.top, 2)

                chipRow([.today, .week, .month, .quarter])
                chipRow([.halfYear, .year, .all])
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func chipRow(_ options: [BrowseSort]) -> some View {
        HStack(spacing: 8) {
            ForEach(options, id: \.self) { option in
                ChipButton(p: p, title: option.title, selected: sort == option) {
                    sort = option
                    Task { await reload() }
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func chipRow(_ options: [BrowseRange]) -> some View {
        HStack(spacing: 8) {
            ForEach(options, id: \.self) { option in
                ChipButton(p: p, title: option.title, selected: range == option) {
                    range = option
                    Task { await reload() }
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var loadingCard: some View {
        HStack(spacing: 12) {
            ProgressView()
            Text(waited > 3 ? "正在加载创意工坊列表…已等 \(waited) 秒" : "正在加载创意工坊列表…")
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
        hasNextPage && items.count < listCap
    }

    // MARK: - 网络

    /// 输入停顿 0.5 秒自动查询。之前必须点放大镜才生效，且首屏还在 loading 时点击会被
    /// `guard !loading` 直接吞掉，看起来就像「搜索是摆设」。
    private func scheduleSearch() {
        searchDebounce?.cancel()
        let work = DispatchWorkItem { Task { await reload() } }
        searchDebounce = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    private func reload() async {
        reloadToken += 1
        let token = reloadToken
        loading = true
        errorText = nil
        infoText = nil
        items = []
        waited = 0
        let ticker = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { break }
                waited += 1
            }
        }
        defer {
            ticker.cancel()
            waited = 0
            if token == reloadToken { loading = false }
        }
        let result = await app.service.browsePage(
            appId: game.appId,
            page: 1,
            searchText: query.isEmpty ? nil : query,
            account: app.account,
            sortValue: sort.browseSortValue,
            days: sort.supportsRange && query.isEmpty ? range.daysValue : nil,
            language: app.settings.language
        )
        guard token == reloadToken else { return }
        items = result.items
        hasNextPage = result.hasNext
        page = 1
        if result.items.isEmpty {
            infoText = result.note.map { "列表没取到：\($0)" }
        } else if let note = result.note {
            infoText = "已用 Steam CM 兜底（\(note)）"
        }
    }

    private func loadMore() async {
        guard !loading, hasNextPage else { return }
        loading = true
        let next = page + 1
        defer { loading = false }
        let result = await app.service.browsePage(
            appId: game.appId,
            page: next,
            searchText: query.isEmpty ? nil : query,
            account: app.account,
            sortValue: sort.browseSortValue,
            days: sort.supportsRange && query.isEmpty ? range.daysValue : nil,
            language: app.settings.language
        )
        guard !result.items.isEmpty else {
            hasNextPage = false
            return
        }
        items.append(contentsOf: result.items)
        hasNextPage = result.hasNext
        page = next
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
        .panel(p, simple: true)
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
            .background(Circle().fill(p.surface.opacity(p.dark ? 0.18 : 0.45)))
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


// MARK: - 排序模型

/// query_type 采用 Steam 的 PublishedFileQueryType 取值。
/// 实测（CM PublishedFile.QueryFiles，Garry's Mod 4000）：
///   0/1/3/6/9/10/11/12/13 有数据；2（最新发布）、4（趋势）、5、7、8 返回 0 条。
/// 之前默认用 4、最新/更新用 2，正是「啥也获取不了」的根因。
enum BrowseSort: String, CaseIterable {
    case trend
    case mostrecent
    case lastupdated
    case subscriptions

    var title: String {
        switch self {
        case .trend: return "热门"
        case .mostrecent: return "最新发布"
        case .lastupdated: return "最近更新"
        case .subscriptions: return "订阅最多"
        }
    }

    /// 与安卓 WorkshopBrowseSortOption 完全一致的 browsesort / actualsort 取值。
    var browseSortValue: String {
        switch self {
        case .trend: return "trend"
        case .mostrecent: return "mostrecent"
        case .lastupdated: return "lastupdated"
        case .subscriptions: return "totaluniquesubscribers"
        }
    }

    var supportsRange: Bool { self == .trend }
}

enum BrowseRange: String, CaseIterable {
    case today
    case week
    case month
    case quarter
    case halfYear
    case year
    case all

    var title: String {
        switch self {
        case .today: return "今日"
        case .week: return "本周"
        case .month: return "30天"
        case .quarter: return "3个月"
        case .halfYear: return "6个月"
        case .year: return "1年"
        case .all: return "全部时间"
        }
    }

    var daysValue: Int {
        switch self {
        case .today: return 1
        case .week: return 7
        case .month: return 30
        case .quarter: return 90
        case .halfYear: return 180
        case .year: return 365
        case .all: return -1
        }
    }
}

// MARK: - 标签按钮

struct ChipButton: View {
    let p: Palette
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        LiquidPressButton(stretch: 0.10, action: action) {
            Text(title)
                .font(.system(size: 13, weight: selected ? .semibold : .regular))
                .foregroundColor(selected ? p.primary : p.onSurfaceVariant)
                .padding(.horizontal, 14)
                .frame(height: 36)
                .background(
                    Capsule().fill(selected ? p.primary.opacity(0.14) : p.surface.opacity(p.dark ? 0.12 : 0.55))
                )
                .overlay(
                    Capsule().stroke(selected ? p.primary.opacity(0.55) : p.glassBorder, lineWidth: 1)
                )
                .clipShape(Capsule())
        }
    }
}
