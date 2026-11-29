import SwiftUI

struct AddGameView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.presentationMode) private var presentation

    @State private var appIdText = ""
    @State private var nameText = ""
    @State private var errorText: String?

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("手动添加")) {
                    TextField("AppID（纯数字）", text: $appIdText)
                        .keyboardType(.numberPad)
                    TextField("游戏名称（可留空）", text: $nameText)
                    Button("添加到游戏库") { addManual() }
                        .disabled(UInt32(appIdText.trimmingCharacters(in: .whitespaces)) == nil)
                }

                Section(header: Text("热门支持创意工坊的游戏")) {
                    ForEach(GameSuggestion.popular) { suggestion in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(suggestion.name).font(.subheadline)
                                Text(String(suggestion.appId))
                                    .font(.caption)
                                    .foregroundColor(Theme.subtle)
                            }
                            Spacer()
                            if app.games.contains(where: { $0.appId == suggestion.appId }) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundColor(Theme.accent)
                            } else {
                                Button("添加") {
                                    app.addGame(appId: suggestion.appId, name: suggestion.name)
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                }

                if let errorText {
                    Section {
                        Text(errorText).font(.footnote).foregroundColor(.red)
                    }
                }

                Section(footer: Text("AppID 可以在 Steam 商店页面链接里找到，例如 store.steampowered.com/app/646570。")) {
                    EmptyView()
                }
            }
            .navigationTitle("添加游戏")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("完成") { presentation.wrappedValue.dismiss() }
                }
            }
        }
        .navigationViewStyle(.stack)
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
        presentation.wrappedValue.dismiss()
    }
}
