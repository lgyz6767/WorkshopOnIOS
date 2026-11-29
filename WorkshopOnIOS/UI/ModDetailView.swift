import SwiftUI

struct ModDetailView: View {
    @EnvironmentObject var app: AppState
    let game: GameEntry
    let summary: PublishedFileDetails

    @State private var details: PublishedFileDetails
    @State private var resolving = false
    @State private var errorText: String?

    init(game: GameEntry, summary: PublishedFileDetails) {
        self.game = game
        self.summary = summary
        _details = State(initialValue: summary)
    }

    private var record: DownloadRecord? {
        app.downloads.first {
            $0.publishedFileId == details.publishedFileId && $0.appId == game.appId
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                RemoteImage(url: .steamPreview(path: details.previewUrl), height: 200)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                VStack(alignment: .leading, spacing: 6) {
                    Text(details.title.isEmpty ? "#\(details.publishedFileId)" : details.title)
                        .font(.title3.weight(.semibold))
                    Text("AppID \(String(game.appId)) · 条目 \(String(details.publishedFileId))")
                        .font(.caption)
                        .foregroundColor(Theme.subtle)
                }

                HStack(spacing: 10) {
                    StatBox(title: "大小", value: ByteText.format(details.fileSize))
                    StatBox(title: "订阅", value: "\(details.subscriptions)")
                    StatBox(title: "浏览", value: "\(details.views)")
                }

                if let errorText {
                    Text(errorText)
                        .font(.footnote)
                        .foregroundColor(.red)
                }

                downloadSection

                if !details.description.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("说明").font(.headline)
                        Text(clean(details.description))
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    .card()
                }
            }
            .padding(16)
        }
        .navigationBarTitleDisplayMode(.inline)
        .task { await refresh() }
    }

    @ViewBuilder
    private var downloadSection: some View {
        if let record, record.isActive {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(record.stateText).font(.subheadline.weight(.medium))
                    Spacer()
                    Text("\(record.fractionText) · \(ByteText.format(record.writtenBytes))/\(ByteText.format(record.totalBytes))")
                        .font(.caption)
                        .foregroundColor(Theme.subtle)
                }
                ProgressView(value: record.fraction)
                HStack {
                    Text("\(record.completedChunks)/\(record.totalChunks) 区块")
                        .font(.caption)
                        .foregroundColor(Theme.subtle)
                    Spacer()
                    Button("取消", role: .destructive) {
                        app.cancelDownload(record)
                    }
                    .font(.footnote)
                }
            }
            .card()
        } else if let record, record.isFinished {
            HStack {
                Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
                Text("已下载到 \(record.title)").font(.subheadline)
                Spacer()
            }
            .card()
            HStack {
                Button("重新下载") { start() }
                    .buttonStyle(.bordered)
                NavigationLink("查看文件") {
                    DownloadDetailView(record: record)
                }
                .buttonStyle(.bordered)
            }
        } else {
            Button {
                start()
            } label: {
                HStack {
                    Spacer()
                    if resolving { ProgressView().padding(.trailing, 6) }
                    Text(resolving ? "准备下载…" : "下载到本机")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                }
                .padding(.vertical, 12)
                .background(Theme.accent)
                .foregroundColor(.white)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .disabled(resolving)
        }
    }

    private func start() {
        resolving = true
        errorText = nil
        let fallback = game.appId
        do {
            let item = try PublishedFileResolver.resolvedItem(from: details, fallbackAppId: fallback)
            app.startDownload(
                appId: game.appId,
                publishedFileId: details.publishedFileId,
                title: details.title,
                gameName: game.name,
                preResolved: item
            )
        } catch {
            errorText = describe(error)
        }
        resolving = false
    }

    private func refresh() async {
        guard details.title.isEmpty || details.description.isEmpty else { return }
        if let fresh = try? await app.service.details(
            appId: game.appId,
            publishedFileId: summary.publishedFileId,
            account: app.account
        ) {
            details = fresh
        }
    }

    private func describe(_ error: Error) -> String {
        if let error = error as? WorkshopError, let text = error.errorDescription {
            return text
        }
        return error.localizedDescription
    }

    private func clean(_ text: String) -> String {
        var value = text
        value = value.replacingOccurrences(of: "[b]", with: "")
        value = value.replacingOccurrences(of: "[/b]", with: "")
        value = value.replacingOccurrences(of: "[i]", with: "")
        value = value.replacingOccurrences(of: "[/i]", with: "")
        value = value.replacingOccurrences(of: "[url]", with: "")
        value = value.replacingOccurrences(of: "[/url]", with: "")
        if let range = value.range(of: "[img]") {
            value = String(value[value.startIndex ..< range.lowerBound])
        }
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct StatBox: View {
    let title: String
    let value: String

    var body: some View {
        VStack(spacing: 4) {
            Text(value).font(.subheadline.weight(.semibold))
            Text(title).font(.caption2).foregroundColor(Theme.subtle)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
