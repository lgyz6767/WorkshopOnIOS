import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var app: AppState
    @State private var showLogin = false
    @State private var showShare = false

    private let languages: [(String, String)] = [
        ("schinese", "简体中文"),
        ("english", "English"),
        ("tchinese", "繁體中文"),
        ("japanese", "日本語"),
    ]

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Steam 账号")) {
                    if let account = app.account {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(account.accountName).font(.subheadline.weight(.medium))
                            Text("SteamID \(String(account.steamId))")
                                .font(.caption)
                                .foregroundColor(Theme.subtle)
                        }
                        Button("退出登录", role: .destructive) { app.signOut() }
                    } else {
                        Button {
                            showLogin = true
                        } label: {
                            Label("登录 Steam 账号", systemImage: "person.crop.circle")
                        }
                        Text("不登录也能下载公开的创意工坊条目，登录后可以下载需要账号权限的内容。")
                            .font(.caption)
                            .foregroundColor(Theme.subtle)
                    }
                }

                Section(header: Text("下载")) {
                    Stepper("并发区块数：\(app.settings.maxConcurrentChunks)", value: Binding(
                        get: { app.settings.maxConcurrentChunks },
                        set: { app.settings.maxConcurrentChunks = $0 }
                    ), in: 1 ... 8)
                    Picker("内容语言", selection: Binding(
                        get: { app.settings.language },
                        set: { app.settings.language = $0 }
                    )) {
                        ForEach(languages, id: \.0) { item in
                            Text(item.1).tag(item.0)
                        }
                    }
                    Text("并发越高越快，但更容易被 CDN 限速；4 是稳妥的默认值。")
                        .font(.caption)
                        .foregroundColor(Theme.subtle)
                }

                Section(header: Text("存储")) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("下载目录").font(.footnote).foregroundColor(Theme.subtle)
                        Text(AppState.outputRoot.path)
                            .font(.caption)
                            .lineLimit(2)
                    }
                    Button {
                        showShare = true
                    } label: {
                        Label("在文件 App 中查看", systemImage: "folder")
                    }
                    Text("已开启文件共享，可在「文件」App 的 我的 iPhone › WorkshopOnIOS › Workshop 中直接访问。")
                        .font(.caption)
                        .foregroundColor(Theme.subtle)
                }

                Section(header: Text("关于")) {
                    InfoRow(title: "版本", value: "1.0.0")
                    InfoRow(title: "协议", value: "Steam CM WebSocket · SteamPipe")
                    Link(destination: URL(string: "https://github.com/Apricityx/WorkshopAndroidDownloader")!) {
                        HStack {
                            Text("原始 Android 项目")
                            Spacer()
                            Image(systemName: "arrow.up.right.square")
                                .foregroundColor(Theme.subtle)
                        }
                    }
                    Text("本应用是从 WorkshopOnAndroidDownloader 移植的原生 iOS 版本，仅用于下载你已拥有游戏的创意工坊内容，请遵守 Steam 订阅协议。")
                        .font(.caption)
                        .foregroundColor(Theme.subtle)
                }
            }
            .navigationTitle("设置")
        }
        .navigationViewStyle(.stack)
        .sheet(isPresented: $showLogin) {
            LoginView()
                .environmentObject(app)
        }
        .sheet(isPresented: $showShare) {
            ShareSheet(items: [AppState.outputRoot])
        }
    }
}
