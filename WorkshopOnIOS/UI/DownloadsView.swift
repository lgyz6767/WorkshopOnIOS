import SwiftUI

struct DownloadsView: View {
    @EnvironmentObject var app: AppState

    private var active: [DownloadRecord] { app.downloads.filter(\.isActive) }
    private var finished: [DownloadRecord] {
        app.downloads.filter { !$0.isActive }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    var body: some View {
        NavigationView {
            Group {
                if app.downloads.isEmpty {
                    EmptyHint(
                        icon: "arrow.down.circle",
                        title: "没有下载任务",
                        message: "在游戏库里挑一个模组，点开详情页就能下载到本机。"
                    )
                } else {
                    List {
                        if !active.isEmpty {
                            Section(header: Text("进行中")) {
                                ForEach(active) { record in
                                    NavigationLink(destination: DownloadDetailView(record: record)) {
                                        DownloadRow(record: record)
                                    }
                                    .swipeActions {
                                        Button(role: .destructive) {
                                            app.cancelDownload(record)
                                        } label: {
                                            Label("取消", systemImage: "xmark")
                                        }
                                    }
                                }
                            }
                        }
                        Section(header: Text("历史")) {
                            ForEach(finished) { record in
                                NavigationLink(destination: DownloadDetailView(record: record)) {
                                    DownloadRow(record: record)
                                }
                                .swipeActions {
                                    Button(role: .destructive) {
                                        app.removeDownload(record, deleteFiles: false)
                                    } label: {
                                        Label("移除", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("下载")
        }
        .navigationViewStyle(.stack)
    }
}

struct DownloadRow: View {
    let record: DownloadRecord

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(record.title.isEmpty ? "#\(record.publishedFileId)" : record.title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                Spacer()
                Text(record.stateText)
                    .font(.caption)
                    .foregroundColor(record.state == "failed" ? .red : Theme.subtle)
            }
            if record.isActive {
                ProgressView(value: record.fraction)
                HStack {
                    Text("\(record.fractionText) · \(ByteText.format(record.writtenBytes))")
                    Spacer()
                    Text(record.gameName)
                }
                .font(.caption2)
                .foregroundColor(Theme.subtle)
            } else {
                HStack {
                    Text(ByteText.format(record.totalBytes > 0 ? record.totalBytes : record.writtenBytes))
                    Spacer()
                    Text(record.gameName)
                }
                .font(.caption)
                .foregroundColor(Theme.subtle)
            }
            if let error = record.errorMessage, record.state == "failed" {
                Text(error).font(.caption2).foregroundColor(.red).lineLimit(2)
            }
        }
        .padding(.vertical, 2)
    }
}

struct DownloadDetailView: View {
    @EnvironmentObject var app: AppState
    let record: DownloadRecord

    @State private var files: [(name: String, size: Int64)] = []
    @State private var showShare = false
    @State private var showDeleteConfirm = false

    var body: some View {
        List {
            Section {
                InfoRow(title: "状态", value: record.stateText)
                InfoRow(title: "游戏", value: record.gameName)
                InfoRow(title: "条目", value: String(record.publishedFileId))
                InfoRow(title: "大小", value: ByteText.format(record.totalBytes > 0 ? record.totalBytes : record.writtenBytes))
                InfoRow(title: "区块", value: "\(record.completedChunks)/\(record.totalChunks)")
                if record.isActive {
                    ProgressView(value: record.fraction)
                }
            }

            Section(header: Text("文件")) {
                if files.isEmpty {
                    Text("目录为空").font(.footnote).foregroundColor(Theme.subtle)
                } else {
                    ForEach(files, id: \.name) { file in
                        HStack {
                            Text(file.name).font(.subheadline)
                            Spacer()
                            Text(ByteText.format(file.size))
                                .font(.caption)
                                .foregroundColor(Theme.subtle)
                        }
                    }
                }
            }

            Section {
                Button {
                    showShare = true
                } label: {
                    Label("用其他 App 打开文件夹", systemImage: "square.and.arrow.up")
                }
                .disabled(files.isEmpty)

                if record.isActive {
                    Button(role: .destructive) {
                        app.cancelDownload(record)
                    } label: {
                        Label("取消下载", systemImage: "xmark.circle")
                    }
                } else {
                    Button {
                        app.retryDownload(record)
                    } label: {
                        Label("重新下载", systemImage: "arrow.clockwise")
                    }
                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        Label("删除文件与记录", systemImage: "trash")
                    }
                }
            }
        }
        .navigationTitle("下载详情")
        .navigationBarTitleDisplayMode(.inline)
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

    private func reload() {
        files = AppState.listFiles(at: URL(fileURLWithPath: record.directoryPath))
    }
}
