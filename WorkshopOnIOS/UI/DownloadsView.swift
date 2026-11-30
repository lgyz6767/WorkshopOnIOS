import SwiftUI

struct DownloadsView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var colorScheme

    let onOpen: (DownloadRecord) -> Void

    private var p: Palette { Palette(colorScheme) }

    private var active: [DownloadRecord] { app.downloads.filter(\.isActive) }
    private var finished: [DownloadRecord] {
        app.downloads.filter { !$0.isActive }.sorted { $0.updatedAt > $1.updatedAt }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                if app.downloads.isEmpty {
                    CenteredPanel(
                        p: p,
                        title: "没有下载任务",
                        message: "在游戏库里挑一个模组，点开详情页就能下载到本机。"
                    )
                    .padding(.top, 24)
                } else {
                    HStack(spacing: 8) {
                        MetricPill(p, text: "运行中 \(active.count)", icon: "arrow.down.circle")
                        MetricPill(p, text: "历史 \(finished.count)", icon: "clock")
                    }
                    .padding(.horizontal, 4)

                    if !active.isEmpty {
                        SectionHeading(p, title: "进行中", subtitle: "下拉列表会实时更新进度。")
                            .padding(.horizontal, 4)
                        ForEach(active) { record in
                            DownloadTaskCard(p: p, record: record, onOpen: { onOpen(record) }, onCancel: {
                                app.cancelDownload(record)
                            })
                        }
                    }

                    if !finished.isEmpty {
                        SectionHeading(p, title: "历史下载", subtitle: "点开可以查看文件、重新下载或删除。")
                            .padding(.horizontal, 4)
                        ForEach(finished) { record in
                            DownloadTaskCard(p: p, record: record, onOpen: { onOpen(record) }, onCancel: {
                                app.removeDownload(record, deleteFiles: false)
                            })
                        }
                    }
                }
            }
            .frame(width: Layout.contentWidth, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.top, 84)
            .padding(.bottom, 100)
        }
    }
}

private struct DownloadTaskCard: View {
    @EnvironmentObject var app: AppState
    let p: Palette
    let record: DownloadRecord
    let onOpen: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(record.title.isEmpty ? "#\(record.publishedFileId)" : record.title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(p.onSurface)
                        .lineLimit(2)
                    Text(record.gameName)
                        .font(.system(size: 12))
                        .foregroundColor(p.onSurfaceVariant)
                }
                Spacer(minLength: 8)
                Text(record.stateText)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(record.state == "failed" ? p.error : p.primary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(p.pillFill)
                    .clipShape(Capsule())
            }

            if record.isActive {
                ProgressView(value: record.fraction).tint(p.primary)
                HStack {
                    Text("\(record.fractionText) · \(ByteText.format(record.writtenBytes))")
                    if let speed = app.speedText(for: record.id) {
                        Text(speed).foregroundColor(p.primary)
                    }
                    Spacer()
                    Text("\(record.completedChunks)/\(record.totalChunks) 区块")
                }
                .font(.system(size: 12))
                .foregroundColor(p.onSurfaceVariant)

                if let step = app.downloadLogs[record.id] {
                    Text(step)
                        .font(.system(size: 11))
                        .foregroundColor(p.onSurfaceVariant)
                        .lineLimit(2)
                }
            } else {
                HStack(spacing: 8) {
                    MetricPill(p, text: ByteText.format(record.totalBytes > 0 ? record.totalBytes : record.writtenBytes), icon: "internaldrive")
                    MetricPill(p, text: timeText(record.updatedAt), icon: "clock")
                }
            }

            if let error = record.errorMessage, record.state == "failed" {
                Text(error)
                    .font(.system(size: 12))
                    .foregroundColor(p.error)
                    .lineLimit(2)
            }

            HStack(spacing: 10) {
                SecondaryButton(p, title: record.isActive ? "取消下载" : "查看详情", icon: record.isActive ? "xmark" : "doc.text") {
                    if record.isActive { onCancel() } else { onOpen() }
                }
                if !record.isActive {
                    SecondaryButton(p, title: "删除", icon: "trash") { onCancel() }
                }
            }
        }
        .panel(p, simple: true)
    }

    private func timeText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MM-dd HH:mm"
        return formatter.string(from: date)
    }
}

struct DownloadDetailView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var colorScheme

    let record: DownloadRecord

    @State private var files: [(name: String, size: Int64)] = []
    @State private var showShare = false
    @State private var showDeleteConfirm = false

    private var p: Palette { Palette(colorScheme) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                summaryCard
                filesCard
                actionsCard
            }
            .frame(width: Layout.contentWidth, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.top, 84)
            .padding(.bottom, 100)
        }
        .onAppear(perform: reload)
        .sheet(isPresented: $showShare) {
            ShareSheet(items: [URL(fileURLWithPath: record.directoryPath)])
        }
        .alert(isPresented: $showDeleteConfirm) {
            Alert(
                title: Text("删除这个下载？"),
                message: Text("会同时删除本机上的模组文件。"),
                primaryButton: .destructive(Text("删除")) {
                    app.removeDownload(record, deleteFiles: true)
                },
                secondaryButton: .cancel(Text("取消"))
            )
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(record.title.isEmpty ? "#\(record.publishedFileId)" : record.title)
                .font(.system(size: 22, weight: .semibold))
                .foregroundColor(p.onSurface)
            Text(record.gameName)
                .font(.system(size: 14))
                .foregroundColor(p.onSurfaceVariant)
            HStack(spacing: 8) {
                MetricPill(p, text: "\(record.appId)", icon: "square.grid.2x2")
                MetricPill(p, text: "\(record.publishedFileId)", icon: "shippingbox")
            }
            HStack(spacing: 8) {
                MetricPill(p, text: record.stateText, icon: "arrow.down.circle")
                MetricPill(p, text: ByteText.format(record.totalBytes > 0 ? record.totalBytes : record.writtenBytes), icon: "internaldrive")
            }
            if record.isActive {
                ProgressView(value: record.fraction).tint(p.primary)
            }
        }
        .panel(p, simple: true)
    }

    private var filesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("文件")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(p.onSurface)
            if files.isEmpty {
                Text("目录为空")
                    .font(.system(size: 13))
                    .foregroundColor(p.onSurfaceVariant)
            } else {
                ForEach(Array(files.enumerated()), id: \.offset) { pair in
                    HStack {
                        Text(pair.element.name)
                            .font(.system(size: 13))
                            .foregroundColor(p.onSurface)
                            .lineLimit(1)
                        Spacer()
                        Text(ByteText.format(pair.element.size))
                            .font(.system(size: 12))
                            .foregroundColor(p.onSurfaceVariant)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(p, simple: true)
    }

    private var actionsCard: some View {
        VStack(spacing: 10) {
            SecondaryButton(p, title: "用其他 App 打开文件夹", icon: "square.and.arrow.up") {
                showShare = true
            }
            .disabled(files.isEmpty)

            if record.isActive {
                SecondaryButton(p, title: "取消下载", icon: "xmark") {
                    app.cancelDownload(record)
                }
            } else {
                SecondaryButton(p, title: "重新下载", icon: "arrow.clockwise") {
                    app.retryDownload(record)
                }
                SecondaryButton(p, title: "删除文件与记录", icon: "trash") {
                    showDeleteConfirm = true
                }
            }
        }
        .panel(p, simple: true)
    }

    private func reload() {
        files = AppState.listFiles(at: URL(fileURLWithPath: record.directoryPath))
    }
}
