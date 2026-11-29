import SwiftUI

struct LibraryView: View {
    @EnvironmentObject var app: AppState
    @State private var showAdd = false

    var body: some View {
        NavigationView {
            Group {
                if app.games.isEmpty {
                    EmptyHint(
                        icon: "square.grid.2x2",
                        title: "还没有添加游戏",
                        message: "添加一个支持创意工坊的 Steam 游戏，就能浏览并下载它的模组。"
                    )
                } else {
                    List {
                        ForEach(app.games) { game in
                            NavigationLink(destination: BrowseView(game: game)) {
                                GameRow(game: game, downloadCount: count(for: game))
                            }
                        }
                        .onDelete { offsets in
                            offsets.map { app.games[$0] }.forEach(app.removeGame)
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("游戏库")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showAdd = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showAdd) {
                AddGameView()
                    .environmentObject(app)
            }
        }
        .navigationViewStyle(.stack)
    }

    private func count(for game: GameEntry) -> Int {
        app.downloads.filter { $0.appId == game.appId && $0.isFinished }.count
    }
}

private struct GameRow: View {
    let game: GameEntry
    let downloadCount: Int

    var body: some View {
        HStack(spacing: 12) {
            RemoteImage(url: .steamHeader(appId: game.appId), height: 48)
                .frame(width: 96, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(game.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text("AppID \(String(game.appId))")
                        .font(.caption)
                        .foregroundColor(Theme.subtle)
                    if downloadCount > 0 {
                        TagText(text: "\(downloadCount) 个模组")
                    }
                }
            }
        }
        .padding(.vertical, 2)
    }
}
