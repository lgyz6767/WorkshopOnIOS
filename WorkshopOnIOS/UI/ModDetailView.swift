import SwiftUI

struct ModDetailView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var colorScheme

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

    private var p: Palette { Palette(colorScheme) }

    private var record: DownloadRecord? {
        app.downloads.first {
            $0.publishedFileId == details.publishedFileId && $0.appId == game.appId
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                summaryCard
                if let errorText {
                    MessageBanner(p: p, text: errorText, error: true)
                }
                actionSection
                if !details.description.isEmpty {
                    descriptionCard
                }
            }
            .frame(width: Layout.contentWidth, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.top, 84)
            .padding(.bottom, 100)
        }
        .task { await refresh() }
    }

    private var title: String {
        details.title.isEmpty ? "#\(details.publishedFileId)" : details.title
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 22, weight: .semibold))
                .foregroundColor(p.onSurface)
                .lineLimit(3)

            Text(game.name)
                .font(.system(size: 14))
                .foregroundColor(p.onSurfaceVariant)

            HStack(spacing: 8) {
                MetricPill(p, text: "\(game.appId)", icon: "square.grid.2x2")
                MetricPill(p, text: "\(details.publishedFileId)", icon: "shippingbox")
            }
            HStack(spacing: 8) {
                MetricPill(p, text: ByteText.format(details.fileSize), icon: "internaldrive")
                MetricPill(p, text: "订阅 \(details.subscriptions)", icon: "arrow.down")
                MetricPill(p, text: "浏览 \(details.views)", icon: "eye")
            }

            RemoteImage(url: .steamPreview(path: details.previewUrl), height: 200)
                .clipShape(RoundedRectangle(cornerRadius: Metric.medium, style: .continuous))
        }
        .panel(p)
    }

    @ViewBuilder
    private var actionSection: some View {
        if let record, record.isActive {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(record.stateText)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(p.onSurface)
                    Spacer()
                    Text("\(record.fractionText)")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(p.primary)
                }
                ProgressView(value: record.fraction)
                    .tint(p.primary)
                HStack {
                    Text("\(ByteText.format(record.writtenBytes)) / \(ByteText.format(record.totalBytes))")
                    if let speed = app.speedText(for: record.id) {
                        Text(speed).foregroundColor(p.primary)
                    }
                    Spacer()
                    Text("\(record.completedChunks)/\(record.totalChunks) 区块")
                }
                .font(.system(size: 12))
                .foregroundColor(p.onSurfaceVariant)

                SecondaryButton(p, title: "取消下载", icon: "xmark") {
                    app.cancelDownload(record)
                }
            }
            .panel(p)
        } else if let record, record.isFinished {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill").foregroundColor(p.tertiary)
                    Text("已下载到本机")
                        .font(.system(size: 14))
                        .foregroundColor(p.onSurface)
                }
                PrimaryButton(p, title: "下载到本机", icon: "arrow.down") { start() }
                SecondaryButton(p, title: "重新下载", icon: "arrow.clockwise") { start() }
            }
            .panel(p)
        } else {
            PrimaryButton(p, title: resolving ? "准备下载…" : "下载到本机", icon: "arrow.down") {
                start()
            }
            .disabled(resolving)
        }
    }

    private var descriptionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("简介")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(p.onSurface)
            Text(plain(details.description))
                .font(.system(size: 14))
                .foregroundColor(p.onSurfaceVariant)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(p)
    }

    private func start() {
        resolving = true
        errorText = nil
        do {
            let item = try PublishedFileResolver.resolvedItem(from: details, fallbackAppId: game.appId)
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

    private func plain(_ text: String) -> String {
        var value = text
        for tag in ["[b]", "[/b]", "[i]", "[/i]", "[url]", "[/url]", "[h1]", "[/h1]", "[list]", "[/list]", "[*]"] {
            value = value.replacingOccurrences(of: tag, with: "")
        }
        if let range = value.range(of: "[img]") {
            value = String(value[value.startIndex ..< range.lowerBound])
        }
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
