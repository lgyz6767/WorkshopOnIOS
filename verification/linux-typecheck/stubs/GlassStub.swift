import SwiftUI

/// 仅用于 Linux 静态检查：真实实现在 WorkshopOnIOS/UI/Glass.swift（依赖 UIKit/CoreAnimation）。
struct GlassBackdrop: View {
    typealias Body = Never
    var body: Never { fatalError() }
    init(cornerRadius: CGFloat, tint: Color = .white, tintAlpha: CGFloat = 0.22) {}
}

extension View {
    func glassBackground(cornerRadius: CGFloat = 18, tint: Color = .white, tintAlpha: CGFloat = 0.22) -> some View { self }
}


/// 仅用于 Linux 静态检查：真实实现由 Glass.swift 中的 dlsym 桥接。
enum GlassEngine {
    static var useLiquidAss = false
    static let injected = false
}

enum LiquidAssBridge {
    static var isAvailable: Bool { false }
}
