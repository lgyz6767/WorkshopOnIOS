import SwiftUI

struct AddGameView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var colorScheme

    let onDone: () -> Void

    @State private var appIdText = ""
    @State private var nameText = ""
    @State private var errorText: String?

    private var p: Palette { Palette(colorScheme) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                manualCard
                suggestionsCard
                if let errorText {
                    MessageBanner(p: p, text: errorText, error: true)
                }
                Text("AppID 可以在 Steam 商店页面链接里找到，例如 store.steampowered.com/app/646570。")
                    .font(.system(size: 11))
                    .foregroundColor(p.onSurfaceVariant)
                    .padding(.horizontal, 4)
            }
            .frame(width: Layout.contentWidth, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.top, 84)
            .padding(.bottom, 100)
        }
    }

    private var manualCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("手动添加")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(p.onSurface)

            field("AppID（纯数字）", text: $appIdText, keyboard: .numberPad)
            field("游戏名称（可留空）", text: $nameText, keyboard: .default)

            PrimaryButton(p, title: "添加到游戏库", icon: "plus") {
                addManual()
            }
            .disabled(UInt32(appIdText.trimmingCharacters(in: .whitespaces)) == nil)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(p)
    }

    private var suggestionsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("热门支持创意工坊的游戏")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(p.onSurface)

            ForEach(GameSuggestion.popular) { suggestion in
                HStack(spacing: 12) {
                    RemoteImage(url: .steamHeader(appId: suggestion.appId), height: 44)
                        .frame(width: 78, height: 44)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(suggestion.name)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(p.onSurface)
                            .lineLimit(1)
                        Text("\(suggestion.appId)")
                            .font(.system(size: 11))
                            .foregroundColor(p.onSurfaceVariant)
                    }
                    Spacer()
                    if app.games.contains(where: { $0.appId == suggestion.appId }) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(p.tertiary)
                    } else {
                        Button {
                            app.addGame(appId: suggestion.appId, name: suggestion.name)
                        } label: {
                            Text("添加")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(p.primary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(p.primary.opacity(0.14))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(p)
    }

    private func field(_ placeholder: String, text: Binding<String>, keyboard: UIKeyboardType) -> some View {
        TextField(placeholder, text: text)
            .font(.system(size: 14))
            .foregroundColor(p.onSurface)
            .keyboardType(keyboard)
            .padding(.horizontal, 14)
            .frame(height: 48)
            .background(GlassBackdrop(cornerRadius: 24, tint: p.surface, tintAlpha: p.dark ? 0.2 : 0.16))
            .overlay(Capsule().stroke(p.glassBorder, lineWidth: 1))
            .clipShape(Capsule())
    }

    private func addManual() {
        let trimmed = appIdText.trimmingCharacters(in: .whitespaces)
        guard let appId = UInt32(trimmed), appId > 0 else {
            errorText = "AppID 必须是正整数"
            return
        }
        let name = nameText.trimmingCharacters(in: .whitespaces)
        app.addGame(appId: appId, name: name.isEmpty ? "App \(appId)" : name)
        errorText = nil
        onDone()
    }
}
