import SwiftUI
import UIKit

/// 应用内的“液态玻璃”表面。
///
/// 参考 winaviation-tweaks/liquidass 的渲染思路（CC BY-NC 4.0）：
/// backdrop 层 + gaussianBlur 滤镜 + 镜面高光 + 1px 边缘。
/// Android 端原版由 com.kyant.backdrop 实现 backdrop blur / lens，iOS 沙盒里没有等价公共 API，
/// 因此这里用 CABackdropLayer + CAFilter 复刻，并在私有类不可用时回退系统模糊，保证可读。
final class GlassBackdropView: UIView {
    private let sheen = CAGradientLayer()
    private let edge = CAShapeLayer()
    private let tintLayer = CALayer()
    private var fallbackBlur: UIVisualEffectView?
    private var glassCornerRadius: CGFloat
    private var glassTint: UIColor
    private var tintAlpha: CGFloat

    init(cornerRadius: CGFloat, tint: UIColor, tintAlpha: CGFloat) {
        self.glassCornerRadius = cornerRadius
        self.glassTint = tint
        self.tintAlpha = tintAlpha
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        self.glassCornerRadius = 24
        self.glassTint = .white
        self.tintAlpha = 0.22
        super.init(coder: coder)
        setup()
    }

    override class var layerClass: AnyClass {
        NSClassFromString("CABackdropLayer") ?? CALayer.self
    }

    var cornerRadius: CGFloat {
        get { glassCornerRadius }
        set {
            glassCornerRadius = newValue
            setNeedsLayout()
        }
    }

    func apply(tint color: UIColor, alpha: CGFloat) {
        glassTint = color
        tintAlpha = alpha
        tintLayer.backgroundColor = color.withAlphaComponent(alpha).cgColor
    }

    private func setup() {
        isUserInteractionEnabled = false
        backgroundColor = .clear
        layer.masksToBounds = true

        configurePrivateBackdrop()

        tintLayer.backgroundColor = glassTint.withAlphaComponent(tintAlpha).cgColor
        layer.addSublayer(tintLayer)

        sheen.colors = [
            UIColor.white.withAlphaComponent(0.28).cgColor,
            UIColor.white.withAlphaComponent(0.04).cgColor,
            UIColor.white.withAlphaComponent(0.10).cgColor,
        ]
        sheen.startPoint = CGPoint(x: 0, y: 0)
        sheen.endPoint = CGPoint(x: 1, y: 1)
        layer.addSublayer(sheen)

        edge.fillColor = UIColor.clear.cgColor
        edge.strokeColor = UIColor.white.withAlphaComponent(0.20).cgColor
        edge.lineWidth = 1
        layer.addSublayer(edge)

        if !layer.isKind(of: (NSClassFromString("CABackdropLayer") ?? CALayer.self)) {
            installFallbackBlur()
        }
    }

    private func configurePrivateBackdrop() {
        guard let backdropClass = NSClassFromString("CABackdropLayer"),
              layer.isKind(of: backdropClass) else { return }

        if layer.responds(to: NSSelectorFromString("setGroupName:")) {
            layer.setValue("top.apricityx.workshop.app", forKey: "groupName")
        }

        guard let filterClass = NSClassFromString("CAFilter"),
              let filter = (filterClass as AnyObject)
                .perform(NSSelectorFromString("filterWithName:"), with: "gaussianBlur")?
                .takeUnretainedValue() as? NSObject,
              filter.responds(to: NSSelectorFromString("setValue:forKey:")) else { return }

        filter.setValue(18, forKey: "inputRadius")
        layer.filters = [filter]
    }

    private func installFallbackBlur() {
        let blur = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterial))
        blur.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        blur.isUserInteractionEnabled = false
        addSubview(blur)
        fallbackBlur = blur
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        fallbackBlur?.frame = bounds
        tintLayer.frame = bounds
        sheen.frame = bounds

        let radius = min(glassCornerRadius, min(bounds.width, bounds.height) / 2)
        layer.cornerRadius = radius
        layer.cornerCurve = .continuous

        let path = UIBezierPath(roundedRect: bounds, cornerRadius: radius)
        edge.frame = bounds
        edge.path = path.cgPath

        let mask = CAShapeLayer()
        mask.path = path.cgPath
        sheen.mask = mask
    }
}

struct GlassBackdrop: UIViewRepresentable {
    var cornerRadius: CGFloat
    var tint: Color = .white
    var tintAlpha: CGFloat = 0.22

    func makeUIView(context: Context) -> GlassBackdropView {
        GlassBackdropView(cornerRadius: cornerRadius, tint: UIColor(tint), tintAlpha: tintAlpha)
    }

    func updateUIView(_ uiView: GlassBackdropView, context: Context) {
        uiView.cornerRadius = cornerRadius
        uiView.apply(tint: UIColor(tint), alpha: tintAlpha)
    }
}

extension View {
    /// 液态玻璃背景（带圆角裁剪）。
    func glassBackground(cornerRadius: CGFloat = 18, tint: Color = .white, tintAlpha: CGFloat = 0.22) -> some View {
        background(GlassBackdrop(cornerRadius: cornerRadius, tint: tint, tintAlpha: tintAlpha))
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}
