import SwiftUI
import UIKit

/// 应用内的“液态玻璃”表面。
///
/// 参考 winaviation-tweaks/liquidass 的实现思路（CC BY-NC 4.0）：
/// backdrop 层 + gaussianBlur 滤镜 + 镜面高光 + 1px 边缘。
/// 该 tweak 本身是注入 SpringBoard/BackBoardd 的系统插件，无法作为库内置；
/// 这里只复刻其视觉要素，并在私有类不可用时回退到系统模糊，保证任何设备上都可读。
final class GlassBackdropView: UIView {
    private let sheen = CAGradientLayer()
    private let edge = CAShapeLayer()
    private let tint = CALayer()
    private var fallbackBlur: UIVisualEffectView?
    private var glassCornerRadius: CGFloat

    init(cornerRadius: CGFloat) {
        self.glassCornerRadius = cornerRadius
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        self.glassCornerRadius = 18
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

    private func setup() {
        isUserInteractionEnabled = false
        backgroundColor = .clear
        layer.masksToBounds = true

        configurePrivateBackdrop()

        tint.backgroundColor = UIColor.systemBackground.withAlphaComponent(0.34).cgColor
        layer.addSublayer(tint)

        sheen.colors = [
            UIColor.white.withAlphaComponent(0.30).cgColor,
            UIColor.white.withAlphaComponent(0.05).cgColor,
            UIColor.white.withAlphaComponent(0.12).cgColor,
        ]
        sheen.startPoint = CGPoint(x: 0, y: 0)
        sheen.endPoint = CGPoint(x: 1, y: 1)
        layer.addSublayer(sheen)

        edge.fillColor = UIColor.clear.cgColor
        edge.strokeColor = UIColor.white.withAlphaComponent(0.24).cgColor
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
            layer.setValue("dylv.liquidglass.app", forKey: "groupName")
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
        tint.frame = bounds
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

    func makeUIView(context: Context) -> GlassBackdropView {
        GlassBackdropView(cornerRadius: cornerRadius)
    }

    func updateUIView(_ uiView: GlassBackdropView, context: Context) {
        uiView.cornerRadius = cornerRadius
    }
}

extension View {
    /// 液态玻璃背景（带圆角裁剪）。
    func glassBackground(cornerRadius: CGFloat = 18) -> some View {
        background(GlassBackdrop(cornerRadius: cornerRadius))
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}
