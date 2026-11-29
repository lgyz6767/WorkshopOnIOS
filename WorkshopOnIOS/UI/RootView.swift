import SwiftUI

struct RootView: View {
    @EnvironmentObject var app: AppState
    @State private var tab = 0

    var body: some View {
        TabView(selection: $tab) {
            LibraryView()
                .tabItem { Label("游戏库", systemImage: "square.grid.2x2") }
                .tag(0)
            DownloadsView()
                .tabItem { Label("下载", systemImage: "arrow.down.circle") }
                .tag(1)
                .badge(app.downloads.filter(\.isActive).count)
            InstalledModsView()
                .tabItem { Label("模组库", systemImage: "shippingbox") }
                .tag(2)
            SettingsView()
                .tabItem { Label("设置", systemImage: "gearshape") }
                .tag(3)
        }
        .accentColor(Theme.accent)
    }
}
