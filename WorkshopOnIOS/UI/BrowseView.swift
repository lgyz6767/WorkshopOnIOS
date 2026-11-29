import SwiftUI

struct BrowseView: View {
    @EnvironmentObject var app: AppState
    let game: GameEntry

    @State private var items: [PublishedFileDetails] = []
    @State private var page: UInt32 = 1
    @State private var query = ""
    @State private var loading = false
    @State private var errorText: String?
    @State private var didLoad = false

    var body: some View {
        Group {
            if items.isEmpty && loading {
                ProgressView("正在连接 Steam…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if items.isEmpty {
                VStack(spacing: 12) {
                    if let errorText {
                        EmptyHint(icon: "exclamationmark.triangle", title: "加载失败", message: errorText)
                    } else {
                        EmptyHint(icon: "magnifyingglass", title: "没有找到条目", message: "换个关键词，或者下拉刷新。")
                    }
                    Button("重新加载") { Task { await reload() } }
                        .buttonStyle(.bordered)
                }
            } else {
                List {
                    ForEach(items, id: \.publishedFileId) { details in
                        NavigationLink(destination: ModDetailView(game: game, summary: details)) {
                            BrowseRow(details: details)
                        }
                    }
                    if items.count >= Int(page) * 30 {
                        Button {
                            Task { await loadMore() }
                        } label: {
                            HStack {
                                Spacer()
                                if loading { ProgressView() } else { Text("加载更多").font(.footnote) }
                                Spacer()
                            }
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle(game.name)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "搜索模组")
        .onSubmit(of: .search) {
            Task { await reload() }
        }
        .refreshable { await reload() }
        .onAppear {
            guard !didLoad else { return }
            didLoad = true
            Task { await reload() }
        }
    }

    private func reload() async {
        guard !loading else { return }
        loading = true
        errorText = nil
        page = 1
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
            items = []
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
            if result.isEmpty {
                page = next
            } else {
                items.append(contentsOf: result)
                page = next
            }
        } catch {
            errorText = describe(error)
        }
        loading = false
    }

    private func describe(_ error: Error) -> String {
        if let error = error as? WorkshopError, let text = error.errorDescription {
            return text
        }
        return error.localizedDescription
    }
}

private struct BrowseRow: View {
    let details: PublishedFileDetails

    var body: some View {
        HStack(spacing: 12) {
            RemoteImage(url: .steamPreview(path: details.previewUrl), height: 56)
                .frame(width: 84, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                Text(details.title.isEmpty ? "#\(details.publishedFileId)" : details.title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(2)
                HStack(spacing: 8) {
                    Text(ByteText.format(details.fileSize))
                    Text("订阅 \(details.subscriptions)")
                    if let url = details.fileURL, !url.isEmpty {
                        TagText(text: "外部链接")
                    }
                }
                .font(.caption)
                .foregroundColor(Theme.subtle)
            }
        }
        .padding(.vertical, 2)
    }
}
