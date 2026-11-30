import SwiftUI

struct ModLibraryView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var colorScheme

    let onOpen: (DownloadRecord) -> Void

    private var p: Palette { Palette(colorScheme) }

    private var installed: [DownloadRecord] {
        app.downloads.filter { $0.isFinished }.sorted { $0.updatedAt > $1.updatedAt }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                summaryCard

                if installed.isEmpty {
                    CenteredPanel(
                        p: p,
                        title: "模组库是空的",
                        message: "下载完成的模组会出现在这里，文件保存在「文件」App 的 我的 iPhone › WorkshopOnIOS › Workshop 中。"
                    )
                } else {
                    SectionHeading(
                        p,
                        title: "已下载模组",
                        subtitle: "点开可以查看文件、重新下载或删除。"
                    )
                    .padding(.horizontal, 4)

                    ForEach(installed) { record in
                        InstalledModCard(p: p, record: record) { onOpen(record) }
                    }
                }
            }
            .frame(width: Layout.contentWidth, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.top, 84)
            .padding(.bottom, 100)
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("模组库")
                .font(.system(size: 22, weight: .semibold))
                .foregroundColor(p.onSurface)
            Text("这里汇总本机已经完整下载的创意工坊条目。")
                .font(.system(size: 14))
                .foregroundColor(p.onSurfaceVariant)
            HStack(spacing: 8) {
                MetricPill(p, text: "\(installed.count) 个模组", icon: "shippingbox")
                MetricPill(p, text: ByteText.format(totalSize), icon: "internaldrive")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(p, simple: true)
    }

    private var totalSize: Int64 {
        installed.reduce(0) { $0 + $1.totalBytes }
    }
}

private struct InstalledModCard: View {
    let p: Palette
    let record: DownloadRecord
    let onOpen: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            RemoteImage(url: .steamHeader(appId: record.appId), height: 104)
                .frame(width: 104, height: 104)
                .clipShape(RoundedRectangle(cornerRadius: Metric.medium, style: .continuous))

            VStack(alignment: .leading, spacing: 6) {
                Text(record.title.isEmpty ? "#\(record.publishedFileId)" : record.title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(p.onSurface)
                    .lineLimit(2)
                Text(record.gameName)
                    .font(.system(size: 12))
                    .foregroundColor(p.onSurfaceVariant)
                HStack(spacing: 8) {
                    MetricPill(p, text: ByteText.format(record.totalBytes), icon: "internaldrive")
                    MetricPill(p, text: dateText(record.updatedAt), icon: "clock")
                }
            }

            Spacer(minLength: 0)

            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(p.onSurfaceVariant)
                .padding(.top, 4)
        }
        .panel(p, simple: true)
        .onTapGesture(perform: onOpen)
    }

    private func dateText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MM-dd"
        return formatter.string(from: date)
    }
}
