import SwiftUI

/// Remote image with a neutral placeholder. Steam header art is used for games.
struct RemoteImage: View {
    let url: URL?
    var height: CGFloat = 160

    var body: some View {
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
                            .foregroundColor(Theme.subtle)
                    }
                }
            } else {
                Image(systemName: "photo")
                    .font(.system(size: 22))
                    .foregroundColor(Theme.subtle)
            }
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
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
