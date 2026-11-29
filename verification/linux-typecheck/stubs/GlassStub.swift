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
