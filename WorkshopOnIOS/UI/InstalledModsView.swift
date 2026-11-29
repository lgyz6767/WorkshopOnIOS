import SwiftUI

struct InstalledModsView: View {
    @EnvironmentObject var app: AppState

    private var installed: [DownloadRecord] {
        app.downloads.filter { $0.isFinished }.sorted { $0.updatedAt > $1.updatedAt }
    }

    var body: some View {
        NavigationView {
            Group {
                if installed.isEmpty {
                    EmptyHint(
                        icon: "shippingbox",
                        title: "模组库是空的",
                        message: "下载完成的模组会出现在这里，可以在「文件」App 的 我的 iPhone › WorkshopOnIOS › Workshop 中找到它们。"
                    )
                } else {
                    List {
                        ForEach(installed) { record in
                            NavigationLink(destination: DownloadDetailView(record: record)) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(record.title.isEmpty ? "#\(record.publishedFileId)" : record.title)
                                        .font(.subheadline.weight(.medium))
                                        .lineLimit(1)
                                    HStack {
                                        Text(record.gameName)
                                        Spacer()
                                        Text(ByteText.format(record.totalBytes))
                                    }
                                    .font(.caption)
                                    .foregroundColor(Theme.subtle)
                                }
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("模组库")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Text(ByteText.format(totalSize))
                        .font(.caption)
                        .foregroundColor(Theme.subtle)
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    private var totalSize: Int64 {
        installed.reduce(0) { $0 + $1.totalBytes }
    }
}
