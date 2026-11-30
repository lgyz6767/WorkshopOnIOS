import SwiftUI

struct LibraryView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var colorScheme

    let onOpenGame: (GameEntry) -> Void
    let onDownloads: () -> Void
    let onSettings: () -> Void
    let onMods: () -> Void

    private var p: Palette { Palette(colorScheme) }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                if app.games.isEmpty {
                    CenteredPanel(
                        p: p,
                        title: "游戏库还是空的",
                        message: "点右上角 + 添加支持创意工坊的游戏。"
                    )
                    .padding(.top, 24)
                } else {
                    SectionHeading(
                        p,
                        title: "已添加的游戏",
                        subtitle: "点击“查看工坊”进入该游戏的创意工坊列表。"
                    )
                    .padding(.horizontal, 4)

                    ForEach(app.games) { game in
                        GameShowcaseCard(
                            p: p,
                            game: game,
                            downloadCount: count(for: game),
                            onPrimary: { onOpenGame(game) },
                            onSecondary: { app.removeGame(game) }
                        )
                    }
                }
            }
            .frame(width: Layout.contentWidth, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.top, 84)
            .padding(.bottom, 100)
        }
        .background(Color.clear)
    }

    private func count(for game: GameEntry) -> Int {
        app.downloads.filter { $0.appId == game.appId && $0.isFinished }.count
    }
}

private struct GameShowcaseCard: View {
    let p: Palette
    let game: GameEntry
    let downloadCount: Int
    let onPrimary: () -> Void
    let onSecondary: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            RemoteImage(url: .steamHeader(appId: game.appId), height: 158)
                .clipShape(RoundedRectangle(cornerRadius: Metric.medium, style: .continuous))

            Text(game.name)
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(p.onSurface)
                .lineLimit(2)

            HStack(spacing: 8) {
                MetricPill(p, text: "\(game.appId)", icon: "square.grid.2x2")
                if downloadCount > 0 {
                    MetricPill(p, text: "\(downloadCount) 个模组", icon: "shippingbox")
                }
            }

            Text("这个游戏支持 Steam 创意工坊。")
                .font(.system(size: 14))
                .foregroundColor(p.onSurfaceVariant)
                .lineLimit(3)

            HStack(spacing: 12) {
                PrimaryButton(p, title: "查看工坊", action: onPrimary)
                SecondaryButton(p, title: "移出游戏库", action: onSecondary)
            }
        }
        .panel(p, simple: true)
    }
}
