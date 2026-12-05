import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var colorScheme

    let onLogin: () -> Void

    @State private var showShare = false

    private var p: Palette { Palette(colorScheme) }

    private let languages: [(String, String)] = [
        ("schinese", "简体中文"),
        ("english", "English"),
        ("tchinese", "繁體中文"),
        ("japanese", "日本語"),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                accountCard
                appearanceCard
                downloadCard
                storageCard
                aboutCard
            }
            .frame(width: Layout.contentWidth, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.top, 84)
            .padding(.bottom, 100)
        }
        .sheet(isPresented: $showShare) {
            ShareSheet(items: [AppState.outputRoot])
        }
    }

    private var accountCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Steam 账号")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(p.onSurface)

            if let account = app.account {
                HStack(spacing: 12) {
                    Image(systemName: "person.fill")
                        .font(.system(size: 18))
                        .foregroundColor(p.primary)
                        .frame(width: 46, height: 46)
                        .background(p.primary.opacity(0.14))
                        .clipShape(Circle())
                    VStack(alignment: .leading, spacing: 4) {
                        Text(account.accountName)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(p.onSurface)
                        Text("SteamID \(String(account.steamId))")
                            .font(.system(size: 12))
                            .foregroundColor(p.onSurfaceVariant)
                    }
                    Spacer()
                }
                SecondaryButton(p, title: "退出登录", icon: "rectangle.portrait.and.arrow.right") {
                    app.signOut()
                }
            } else {
                Text("不登录也能下载公开条目，登录后可以下载需要账号权限的内容。")
                    .font(.system(size: 13))
                    .foregroundColor(p.onSurfaceVariant)
                PrimaryButton(p, title: "登录 Steam 账号", icon: "person.crop.circle") {
                    onLogin()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(p)
    }

    private var appearanceCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("界面")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(p.onSurface)

            Toggle(isOn: Binding(
                get: { app.settings.useLiquidAssGlass },
                set: { app.settings.useLiquidAssGlass = $0 }
            )) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("liquidass 液态玻璃引擎")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(p.onSurface)
                    Text(GlassEngine.injected
                         ? "已检测到 liquidass 注入：底栏改用系统原生标签栏，玻璃由插件直接 hook 渲染"
                         : "开启后底栏改用系统原生标签栏；需要安装 liquidass 插件才会出现真玻璃")
                        .font(.system(size: 11))
                        .foregroundColor(p.onSurfaceVariant)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(p.primary)

            Text(LiquidAssBridge.isAvailable
                 ? "已检测到 liquidass 运行时，玻璃面板将直接调用 LGLiquidGlassViewCreate。"
                 : "当前进程未检测到 liquidass，开启后玻璃面板仍使用内置模糊，装好插件并注销后即可生效。")
                .font(.system(size: 11))
                .foregroundColor(LiquidAssBridge.isAvailable ? p.primary : p.onSurfaceVariant)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(p)
    }

    private var downloadCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("下载")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(p.onSurface)

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("并发区块数")
                        .font(.system(size: 14))
                        .foregroundColor(p.onSurface)
                    Text("并发越高越快，但更容易被 CDN 限速")
                        .font(.system(size: 11))
                        .foregroundColor(p.onSurfaceVariant)
                }
                Spacer()
                HStack(spacing: 10) {
                    stepButton("minus") {
                        app.settings.maxConcurrentChunks = max(1, app.settings.maxConcurrentChunks - 1)
                    }
                    Text("\(app.settings.maxConcurrentChunks)")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(p.onSurface)
                        .frame(width: 22)
                    stepButton("plus") {
                        app.settings.maxConcurrentChunks = min(8, app.settings.maxConcurrentChunks + 1)
                    }
                }
            }

            Text("内容语言")
                .font(.system(size: 13))
                .foregroundColor(p.onSurfaceVariant)
            HStack(spacing: 8) {
                ForEach(languages, id: \.0) { item in
                    Button {
                        app.settings.language = item.0
                    } label: {
                        Text(item.1)
                            .font(.system(size: 12, weight: app.settings.language == item.0 ? .semibold : .regular))
                            .foregroundColor(app.settings.language == item.0 ? p.primary : p.onSurface)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(app.settings.language == item.0 ? p.primary.opacity(0.16) : p.pillFill)
                            .overlay(Capsule().stroke(app.settings.language == item.0 ? p.primary.opacity(0.5) : p.glassBorder, lineWidth: 1))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(p)
    }

    private var storageCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("存储")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(p.onSurface)
            Text(AppState.outputRoot.path)
                .font(.system(size: 12))
                .foregroundColor(p.onSurfaceVariant)
                .lineLimit(2)
            SecondaryButton(p, title: "在文件 App 中查看", icon: "folder") {
                showShare = true
            }
            Text("已开启文件共享，可在「文件」App 的 我的 iPhone › WorkshopOnIOS › Workshop 中直接访问。")
                .font(.system(size: 11))
                .foregroundColor(p.onSurfaceVariant)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(p)
    }

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("关于")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(p.onSurface)
            HStack(spacing: 8) {
                MetricPill(p, text: "1.0.0", icon: "info.circle")
                MetricPill(p, text: "iOS 原生移植", icon: "applelogo")
            }
            Text("本应用是 WorkshopOnAndroidDownloader 的原生 iOS 移植，界面按原版液态玻璃前端还原，仅用于下载你已拥有游戏的创意工坊内容。")
                .font(.system(size: 12))
                .foregroundColor(p.onSurfaceVariant)
            Link(destination: URL(string: "https://github.com/Apricityx/WorkshopAndroidDownloader")!) {
                HStack {
                    Text("原始 Android 项目")
                        .font(.system(size: 13))
                        .foregroundColor(p.primary)
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 12))
                        .foregroundColor(p.primary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(p)
    }

    private func stepButton(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(p.onSurface)
                .frame(width: 34, height: 34)
                .background(GlassBackdrop(cornerRadius: 17, tint: p.surface, tintAlpha: p.dark ? 0.2 : 0.16))
                .overlay(Circle().stroke(p.glassBorder, lineWidth: 1))
                .clipShape(Circle())
        }
        .buttonStyle(PlainButtonStyle())
    }
}
