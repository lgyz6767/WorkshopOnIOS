import SwiftUI

enum AppScreen {
    case library
    case browse
    case detail
    case downloads
    case downloadDetail
    case modLibrary
    case settings
    case addGame
    case login
}

/// 自绘的安卓式外框：壁纸 + 顶部悬浮胶囊标题栏 + 底部胶囊标签栏。
struct RootView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var colorScheme

    @State private var stack: [AppScreen] = [.library]
    @State private var game: GameEntry?
    @State private var details: PublishedFileDetails?
    @State private var record: DownloadRecord?
    @State private var nativeTab: Int = 0

    private var p: Palette { Palette(colorScheme) }
    private var current: AppScreen { stack.last ?? .library }
    private var isRoot: Bool { stack.count <= 1 }
    /// liquidass 模式且处于根页面时，底栏交给系统原生 UITabBar，让插件把它 hook 成液态玻璃。
    private var usesNativeChrome: Bool { GlassEngine.useLiquidAss && isRoot }
    private var effective: AppScreen {
        usesNativeChrome ? (nativeTab == 0 ? .library : .modLibrary) : current
    }

    var body: some View {
        ZStack {
            LiquidWallpaper(p: p)

            if usesNativeChrome {
                nativeTabs
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            VStack(spacing: 0) {
                topBar
                Spacer()
                if isRoot && !usesNativeChrome {
                    bottomBar
                }
            }
        }
        .onAppear {
            // 注入了 liquidass 的包默认按液态玻璃启动，不用用户再手动开开关。
            if GlassEngine.injected && !app.settings.useLiquidAssGlass {
                app.settings.useLiquidAssGlass = true
            }
            GlassEngine.useLiquidAss = app.settings.useLiquidAssGlass
        }
        .onChange(of: app.settings.useLiquidAssGlass) { enabled in
            GlassEngine.useLiquidAss = enabled
        }
    }

    // MARK: - 原生底栏（liquidass 模式）

    private var nativeTabs: some View {
        TabView(selection: $nativeTab) {
            LibraryView(
                onOpenGame: { entry in
                    game = entry
                    push(.browse)
                },
                onDownloads: { push(.downloads) },
                onSettings: { push(.settings) },
                onMods: {
                    stack = [.library]
                    nativeTab = 1
                }
            )
            .tabItem {
                Label("游戏库", systemImage: "arrow.down.to.line")
            }
            .tag(0)

            ModLibraryView(onOpen: { item in
                record = item
                push(.downloadDetail)
            })
            .tabItem {
                Label("模组库", systemImage: "shippingbox")
            }
            .tag(1)
        }
        .accentColor(p.primary)
    }

    // MARK: - 路由

    private var title: String {
        switch effective {
        case .library: return "游戏库"
        case .browse: return game?.name ?? "创意工坊"
        case .detail: return details?.title ?? "模组详情"
        case .downloads: return "下载中心"
        case .downloadDetail: return record?.title ?? "任务详情"
        case .modLibrary: return "模组库"
        case .settings: return "设置"
        case .addGame: return "添加游戏"
        case .login: return "登录 Steam"
        }
    }

    private func push(_ screen: AppScreen) {
        withAnimation(.easeOut(duration: 0.22)) { stack.append(screen) }
    }

    private func pop() {
        guard stack.count > 1 else { return }
        withAnimation(.easeOut(duration: 0.22)) { stack.removeLast() }
    }

    private func select(_ screen: AppScreen) {
        withAnimation(.easeOut(duration: 0.22)) { stack = [screen] }
    }

    // MARK: - 内容

    @ViewBuilder
    private var content: some View {
        switch current {
        case .library:
            LibraryView(
                onOpenGame: { entry in
                    game = entry
                    push(.browse)
                },
                onDownloads: { push(.downloads) },
                onSettings: { push(.settings) },
                onMods: { select(.modLibrary) }
            )
        case .browse:
            if let game {
                BrowseView(
                    game: game,
                    onOpenDetail: { item in
                        details = item
                        self.game = game
                        push(.detail)
                    }
                )
            }
        case .detail:
            if let game, let details {
                ModDetailView(game: game, summary: details)
            }
        case .downloads:
            DownloadsView(onOpen: { item in
                record = item
                push(.downloadDetail)
            })
        case .downloadDetail:
            if let record {
                DownloadDetailView(record: record)
            }
        case .modLibrary:
            ModLibraryView(onOpen: { item in
                record = item
                push(.downloadDetail)
            })
        case .settings:
            SettingsView(onLogin: { push(.login) })
        case .addGame:
            AddGameView(onDone: { pop() })
        case .login:
            LoginView(onDone: { pop() })
        }
    }

    // MARK: - 顶部栏

    private var topBar: some View {
        HStack(spacing: 10) {
            if !isRoot {
                GlassIconButton(p: p, icon: "chevron.left", size: 48) { pop() }
            }

            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(p.onSurface)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassCapsule(p, height: 52, horizontalPadding: 18)

            HStack(spacing: 10) {
                if effective != .downloads {
                    GlassIconButton(
                        p: p,
                        icon: "arrow.down.to.line",
                        badge: app.downloads.filter(\.isActive).count
                    ) { push(.downloads) }
                }
                if effective == .library {
                    GlassIconButton(p: p, icon: "plus") { push(.addGame) }
                    GlassIconButton(p: p, icon: "gearshape") { push(.settings) }
                }
                if effective == .modLibrary {
                    GlassIconButton(p: p, icon: "square.grid.2x2") { push(.library) }
                    GlassIconButton(p: p, icon: "gearshape") { push(.settings) }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    // MARK: - 底部胶囊标签

    private var bottomBar: some View {
        HStack(spacing: 0) {
            tabButton(title: "游戏库", icon: "arrow.down.to.line", selected: current == .library) {
                select(.library)
            }
            tabButton(title: "模组库", icon: "shippingbox", selected: current == .modLibrary) {
                select(.modLibrary)
            }
        }
        .padding(6)
        .background(GlassBackdrop(cornerRadius: 30, tint: p.surface, tintAlpha: p.dark ? 0.28 : 0.24))
        .overlay(Capsule().stroke(p.glassBorder, lineWidth: 1))
        .clipShape(Capsule())
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }

    private func tabButton(title: String, icon: String, selected: Bool, action: @escaping () -> Void) -> some View {
        LiquidPressButton(stretch: 0.14, action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: 15, weight: .semibold))
                Text(title).font(.system(size: 11, weight: .medium))
            }
            .foregroundColor(p.onSurface)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(
                Capsule().fill(selected ? p.primary.opacity(p.dark ? 0.22 : 0.16) : Color.clear)
            )
            .clipShape(Capsule())
        }
    }
}
