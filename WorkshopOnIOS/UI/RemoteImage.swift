import SwiftUI

/// Remote image with a neutral placeholder. Steam header art is used for games.
struct RemoteImage: View {
    let url: URL?
    var height: CGFloat = 160

    var body: some View {
        // 关键：先用 Color.clear 占位决定布局尺寸，图片只放在 overlay 里。
        // 若把 resizable 图片直接放进 ZStack，它会带回原图固有宽度（1920），
        // 把整张卡片撑得比屏幕还宽，导致右侧被裁掉。
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .overlay(
                ZStack {
                    Rectangle().fill(Color(uiColor: .tertiarySystemFill))
                    if let url {
                        AsyncImage(url: url) { phase in
                            switch phase {
                            case let .success(image):
                                image.resizable().scaledToFill()
                            default:
                                Image(systemName: "photo")
                                    .font(.system(size: 22))
                                    .foregroundColor(Color.gray)
                            }
                        }
                    } else {
                        Image(systemName: "photo")
                            .font(.system(size: 22))
                            .foregroundColor(Color.gray)
                    }
                }
                .clipped()
            )
            .clipped()
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

extension URL {
    static func steamHeader(appId: UInt32) -> URL? {
        URL(string: "https://cdn.cloudflare.steamstatic.com/steam/apps/\(appId)/header.jpg")
    }

    static func steamPreview(path: String) -> URL? {
        guard !path.isEmpty else { return nil }
        if path.hasPrefix("http") { return URL(string: path) }
        return URL(string: "https://steamcommunity-a.akamaihd.net/ugc/\(path)")
    }
}
