import SwiftUI

// MARK: - Palette（对齐 Android 端 ui/theme/Color.kt 与 Theme.kt 的液态配色）

struct Palette {
    let dark: Bool

    init(_ scheme: ColorScheme) {
        dark = scheme == .dark
    }

    var background: Color { dark ? Color(hex: 0x071521) : Color(hex: 0xEAF4FF) }
    var primary: Color { dark ? Color(hex: 0x8AC7FF) : Color(hex: 0x0D7FEA) }
    var secondary: Color { dark ? Color(hex: 0xFFC3A5) : Color(hex: 0xFFA17C) }
    var tertiary: Color { dark ? Color(hex: 0x83E2D0) : Color(hex: 0x5ECDBA) }
    var surface: Color { dark ? Color(hex: 0x0F2031) : .white }
    var onSurface: Color { dark ? Color(hex: 0xE6F1FF) : Color(hex: 0x102033) }
    var onSurfaceVariant: Color { dark ? Color(hex: 0x9AB2C9) : Color(hex: 0x516479) }
    var error: Color { Color(hex: 0xE0574C) }

    /// 卡片/胶囊的半透明底色（Android 为 surface α0.22）
    var glassFill: Color { surface.opacity(dark ? 0.26 : 0.22) }
    var glassBorder: Color { onSurface.opacity(0.10) }
    var pillFill: Color { surface.opacity(dark ? 0.22 : 0.16) }

    var wallpaperStops: [Color] {
        dark
            ? [Color(hex: 0x06131E), Color(hex: 0x0D2234), Color(hex: 0x081A28)]
            : [Color(hex: 0xF3F8FF), Color(hex: 0xE6F1FF), Color(hex: 0xFFF1E9)]
    }
    var blueGlow: Color { dark ? Color(hex: 0x0F8BFF).opacity(0.48) : Color(hex: 0x2B8BFF).opacity(0.35) }
    var peachGlow: Color { dark ? Color(hex: 0xFF9B6A).opacity(0.34) : Color(hex: 0xFFB38C).opacity(0.28) }
    var mintGlow: Color { dark ? Color(hex: 0x2DD5B6).opacity(0.22) : Color(hex: 0x6EE0C9).opacity(0.22) }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

// MARK: - 尺寸（dp ≈ pt）

enum Layout {
    /// 屏幕宽度减去左右各 16pt 的正文宽度（与 Android 端 16dp 边距一致）
    static var contentWidth: CGFloat {
        max(0, UIScreen.main.bounds.width - 32)
    }
}

enum Metric {
    static let small: CGFloat = 20
    static let medium: CGFloat = 24
    static let large: CGFloat = 30
    static let extraLarge: CGFloat = 36
}

// MARK: - 玻璃壁纸

struct LiquidWallpaper: View {
    let p: Palette

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            let side = min(w, h)
            ZStack {
                LinearGradient(colors: p.wallpaperStops, startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle()
                    .fill(RadialGradient(colors: [p.blueGlow, .clear], center: .center, startRadius: 0, endRadius: side * 0.52))
                    .frame(width: side * 1.04, height: side * 1.04)
                    .position(x: w * 0.15, y: h * 0.18)
                    .blur(radius: 8)
                Circle()
                    .fill(RadialGradient(colors: [p.peachGlow, .clear], center: .center, startRadius: 0, endRadius: side * 0.4))
                    .frame(width: side * 0.8, height: side * 0.8)
                    .position(x: w * 0.88, y: h * 0.2)
                    .blur(radius: 8)
                Circle()
                    .fill(RadialGradient(colors: [p.mintGlow, .clear], center: .center, startRadius: 0, endRadius: side * 0.44))
                    .frame(width: side * 0.88, height: side * 0.88)
                    .position(x: w * 0.72, y: h * 0.82)
                    .blur(radius: 10)
            }
        }
        .background(p.background)
        .ignoresSafeArea()
    }
}

// MARK: - 面板卡片

struct PanelStyle: ViewModifier {
    let p: Palette
    var radius: CGFloat = Metric.large
    var padding: CGFloat = 16
    /// 列表里成百上千个卡片用真模糊会拖垮渲染，轻量模式只铺半透明底色。
    var simple = false

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(panelBackground)
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(p.glassBorder, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .shadow(color: p.onSurface.opacity(p.dark ? 0.28 : 0.10), radius: useSimple ? 6 : 18, x: 0, y: useSimple ? 3 : 8)
    }

    /// 液态模式下整块面板也走轻量底：真玻璃每个实例都要做一次背景折射采样，
    /// 页面里放十几块就会掉帧，而大面板本来就遮住了背景，换成半透明色观感几乎一致。
    private var useSimple: Bool { simple || GlassEngine.useLiquidAss }

    @ViewBuilder
    private var panelBackground: some View {
        if useSimple {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(p.surface.opacity(p.dark ? 0.14 : 0.42))
        } else {
            GlassBackdrop(cornerRadius: radius, tint: p.surface, tintAlpha: p.dark ? 0.16 : 0.10)
        }
    }
}

extension View {
    func panel(_ p: Palette, radius: CGFloat = Metric.large, padding: CGFloat = 16, simple: Bool = false) -> some View {
        modifier(PanelStyle(p: p, radius: radius, padding: padding, simple: simple))
    }

    func glassCapsule(_ p: Palette, height: CGFloat, horizontalPadding: CGFloat = 16) -> some View {
        self
            .padding(.horizontal, horizontalPadding)
            .frame(height: height)
            .background(GlassBackdrop(cornerRadius: height / 2, tint: p.surface, tintAlpha: p.dark ? 0.16 : 0.10))
            .overlay(Capsule().stroke(p.glassBorder, lineWidth: 1))
            .clipShape(Capsule())
    }
}

// MARK: - 文本

struct SectionHeading: View {
    let p: Palette
    let title: String
    let subtitle: String?

    init(_ p: Palette, title: String, subtitle: String? = nil) {
        self.p = p
        self.title = title
        self.subtitle = subtitle
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(p.onSurface)
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundColor(p.onSurfaceVariant)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct MetricPill: View {
    let p: Palette
    let text: String
    let icon: String?

    init(_ p: Palette, text: String, icon: String? = nil) {
        self.p = p
        self.text = text
        self.icon = icon
    }

    var body: some View {
        HStack(spacing: 6) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 12))
                    .foregroundColor(p.onSurfaceVariant)
            }
            Text(text)
                .font(.system(size: 12))
                .foregroundColor(p.onSurface)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(p.pillFill)
        .overlay(RoundedRectangle(cornerRadius: Metric.small, style: .continuous).stroke(p.glassBorder, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: Metric.small, style: .continuous))
    }
}

struct MessageBanner: View {
    let p: Palette
    let text: String
    var error: Bool = false

    var body: some View {
        Text(text)
            .font(.system(size: 14))
            .foregroundColor(error ? p.error : p.onSurfaceVariant)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(p.pillFill)
            .overlay(RoundedRectangle(cornerRadius: Metric.medium, style: .continuous).stroke((error ? p.error : p.onSurfaceVariant).opacity(0.18), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: Metric.medium, style: .continuous))
    }
}

struct CenteredPanel: View {
    let p: Palette
    let title: String
    let message: String
    var action: String? = nil
    var onAction: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(p.onSurface)
            Text(message)
                .font(.system(size: 14))
                .foregroundColor(p.onSurfaceVariant)
                .fixedSize(horizontal: false, vertical: true)
            if let action, let onAction {
                PrimaryButton(p, title: action, action: onAction)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(p)
        .padding(.horizontal, 8)
    }
}

// MARK: - 按钮

struct PrimaryButton: View {
    let p: Palette
    let title: String
    var icon: String? = nil
    let action: () -> Void

    init(_ p: Palette, title: String, icon: String? = nil, action: @escaping () -> Void) {
        self.p = p
        self.title = title
        self.icon = icon
        self.action = action
    }

    var body: some View {
        LiquidPressButton(stretch: 0.12, action: action) {
            HStack(spacing: 8) {
                if let icon {
                    Image(systemName: icon).font(.system(size: 15, weight: .semibold))
                }
                Text(title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
            }
            .foregroundColor(p.dark ? p.onSurface : .white)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(
                LinearGradient(
                    colors: [p.primary.opacity(0.95), p.primary.opacity(0.72)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay(Capsule().stroke(p.primary.opacity(0.55), lineWidth: 1))
            .clipShape(Capsule())
        }
    }
}

struct SecondaryButton: View {
    let p: Palette
    let title: String
    var icon: String? = nil
    let action: () -> Void

    init(_ p: Palette, title: String, icon: String? = nil, action: @escaping () -> Void) {
        self.p = p
        self.title = title
        self.icon = icon
        self.action = action
    }

    var body: some View {
        LiquidPressButton(stretch: 0.12, action: action) {
            HStack(spacing: 8) {
                if let icon {
                    Image(systemName: icon).font(.system(size: 15))
                }
                Text(title).font(.system(size: 15, weight: .medium)).lineLimit(1)
            }
            .foregroundColor(p.onSurface)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(GlassBackdrop(cornerRadius: 24, tint: p.surface, tintAlpha: p.dark ? 0.12 : 0.08))
            .overlay(Capsule().stroke(p.glassBorder, lineWidth: 1))
            .clipShape(Capsule())
        }
    }
}

struct GlassIconButton: View {
    let p: Palette
    let icon: String
    var badge: Int = 0
    var size: CGFloat = 48
    let action: () -> Void

    var body: some View {
        LiquidPressButton(stretch: 0.26, action: action) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundColor(p.onSurface)
                    .frame(width: size, height: size)
                    .background(GlassBackdrop(cornerRadius: size / 2, tint: p.surface, tintAlpha: p.dark ? 0.16 : 0.10))
                    .overlay(Circle().stroke(p.glassBorder, lineWidth: 1))
                    .clipShape(Circle())

                if badge > 0 {
                    Text("\(min(badge, 99))")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(p.primary))
                        .offset(x: 4, y: -2)
                }
            }
        }
    }
}

// MARK: - 按压形变

/// 按住后可以拖动，胶囊/圆形会朝拖动方向拉长、垂直方向压扁，松手用弹簧回弹。
/// 对应安卓原版 liquid glass 按钮的“果冻”手感。
struct LiquidPressButton<Label: View>: View {
    var stretch: CGFloat = 0.20
    var limit: CGFloat = 110
    var haptic = true
    let action: () -> Void
    @ViewBuilder var label: () -> Label

    @State private var pressed = false
    @State private var drag: CGSize = .zero

    var body: some View {
        let shape = deformation
        label()
            .scaleEffect(x: shape.x, y: shape.y, anchor: .center)
            .offset(x: drag.width * 0.20, y: drag.height * 0.20)
            .animation(.interactiveSpring(response: 0.16, dampingFraction: 0.72, blendDuration: 0), value: drag)
            .animation(.interpolatingSpring(stiffness: 380, damping: 22), value: pressed)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if !pressed {
                            pressed = true
                            if haptic {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            }
                        }
                        drag = value.translation
                    }
                    .onEnded { value in
                        let moved = hypot(value.translation.width, value.translation.height)
                        withAnimation(.interpolatingSpring(stiffness: 300, damping: 12)) {
                            drag = .zero
                            pressed = false
                        }
                        if moved < 12 {
                            action()
                        }
                    }
            )
            .accessibilityAddTraits(.isButton)
    }

    private var deformation: (x: CGFloat, y: CGFloat) {
        let dx = max(-1, min(1, drag.width / limit))
        let dy = max(-1, min(1, drag.height / limit))
        let base: CGFloat = pressed ? 0.94 : 1
        let sx = base * (1 + stretch * abs(dx) - stretch * 0.45 * abs(dy))
        let sy = base * (1 + stretch * abs(dy) - stretch * 0.45 * abs(dx))
        return (max(0.72, sx), max(0.72, sy))
    }
}

// MARK: - 工具

struct ByteText {
    static func format(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: max(0, bytes))
    }
}
