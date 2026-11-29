import SwiftUI
import UIKit
import Darwin

/// 全局玻璃模式。开启后优先使用 liquidass 注入进程导出的真玻璃，失败自动回退。
enum GlassEngine {
    static var useLiquidAss = false
}

/// liquidass 的对外入口 `LGLiquidGlassViewCreate`，运行时用 dlsym 解析。
/// 未安装/未注入时返回 nil，不产生链接依赖。
enum LiquidAssBridge {
    typealias CreateFn = @convention(c) (CGRect, NSString, NSDictionary?, AutoreleasingUnsafeMutablePointer<NSError?>?) -> UIView?

    static let create: CreateFn? = {
        guard let handle = dlopen(nil, RTLD_LAZY) else { return nil }
        guard let symbol = dlsym(handle, "LGLiquidGlassViewCreate") else { return nil }
        return unsafeBitCast(symbol, to: CreateFn.self)
    }()

    static var isAvailable: Bool { create != nil }

    static func make(frame: CGRect, identifier: String, cornerRadius: CGFloat) -> UIView? {
        guard let create else { return nil }
        guard let view = create(frame, identifier as NSString, nil, nil) else { return nil }
        if view.responds(to: NSSelectorFromString("setLgCornerRadius:")) {
            view.setValue(cornerRadius, forKey: "lgCornerRadius")
        }
        if view.responds(to: NSSelectorFromString("lgRefresh")) {
            _ = view.perform(NSSelectorFromString("lgRefresh"))
        }
        view.isUserInteractionEnabled = false
        return view
    }
}

/// 应用内的液态玻璃表面。
///
/// 说明：liquidass（winaviation-tweaks/liquidass, CC BY-NC 4.0）的玻璃不是“一个可链接的库”，
/// 它靠 SpringBoard/BackBoardd 注入拿到系统级 CABackdropLayer（会采集窗口服务器合成前的真实背景），
/// 再用私有 CAFilter(lens/gaussianBlur) 折射。.app 沙盒里没有窗口服务器权限，
/// CABackdropLayer 采不到背景，只会得到一层白片——这就是之前“假玻璃”的来源。
///
/// 因此这里放弃私有 backdrop，改用公开 API 组合出真实的折射观感：
/// 系统材质模糊（真实采集本窗口后方内容） + 饱和度提亮 + 半透明色层
/// + 斜向镜面高光 + 底部内阴影 + 1px 亮边。视觉上接近 iOS 26 的玻璃，且在沙盒里真的有效。
final class GlassBackdropView: UIView {
    private let blur = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterial))
    private let tintLayer = CALayer()
    private let sheen = CAGradientLayer()
    private let innerShadow = CAGradientLayer()
    private let edge = CAShapeLayer()

    private var glassCornerRadius: CGFloat
    private var glassTint: UIColor
    private var tintAlpha: CGFloat
    private var realGlass: UIView?
    private var realGlassIdentifier: String

    init(cornerRadius: CGFloat, tint: UIColor, tintAlpha: CGFloat) {
        glassCornerRadius = cornerRadius
        glassTint = tint
        self.tintAlpha = tintAlpha
        realGlassIdentifier = "Default"
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        glassCornerRadius = 24
        glassTint = .white
        tintAlpha = 0.12
        realGlassIdentifier = "Default"
        super.init(coder: coder)
        setup()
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
        layer.masksToBounds = false

        blur.isUserInteractionEnabled = false
        blur.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(blur)

        tintLayer.backgroundColor = glassTint.withAlphaComponent(tintAlpha).cgColor
        layer.addSublayer(tintLayer)

        // 斜向镜面高光：左上亮、中段透、右下再抬一点
        sheen.colors = [
            UIColor.white.withAlphaComponent(0.42).cgColor,
            UIColor.white.withAlphaComponent(0.10).cgColor,
            UIColor.white.withAlphaComponent(0.02).cgColor,
            UIColor.white.withAlphaComponent(0.16).cgColor,
        ]
        sheen.locations = [0, 0.28, 0.62, 1]
        sheen.startPoint = CGPoint(x: 0, y: 0)
        sheen.endPoint = CGPoint(x: 1, y: 1)
        layer.addSublayer(sheen)

        // 底部内阴影，让玻璃“有厚度”
        innerShadow.colors = [
            UIColor.clear.cgColor,
            UIColor.clear.cgColor,
            UIColor.black.withAlphaComponent(0.10).cgColor,
        ]
        innerShadow.locations = [0, 0.72, 1]
        innerShadow.startPoint = CGPoint(x: 0.5, y: 0)
        innerShadow.endPoint = CGPoint(x: 0.5, y: 1)
        layer.addSublayer(innerShadow)

        // 1px 亮边
        edge.fillColor = UIColor.clear.cgColor
        edge.strokeColor = UIColor.white.withAlphaComponent(0.34).cgColor
        edge.lineWidth = 1
        layer.addSublayer(edge)
    }

    /// 按当前模式装载/卸载真玻璃层。
    func refreshEngine() {
        if GlassEngine.useLiquidAss, realGlass == nil {
            if let view = LiquidAssBridge.make(frame: bounds, identifier: realGlassIdentifier, cornerRadius: glassCornerRadius) {
                view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                addSubview(view)
                realGlass = view
                // 真玻璃已经自带折射/高光，内置模糊和镜面全部让位，避免两层叠出灰雾。
                setFallbackHidden(true)
            }
        } else if !GlassEngine.useLiquidAss, let view = realGlass {
            view.removeFromSuperview()
            realGlass = nil
            setFallbackHidden(false)
        }
    }

    private func setFallbackHidden(_ hidden: Bool) {
        blur.isHidden = hidden
        tintLayer.isHidden = hidden
        sheen.isHidden = hidden
        innerShadow.isHidden = hidden
        edge.isHidden = hidden
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        realGlass?.frame = bounds
        blur.frame = bounds
        tintLayer.frame = bounds
        sheen.frame = bounds
        innerShadow.frame = bounds

        let radius = min(glassCornerRadius, min(bounds.width, bounds.height) / 2)
        layer.cornerRadius = radius
        layer.cornerCurve = .continuous
        layer.masksToBounds = true

        let path = UIBezierPath(roundedRect: bounds, cornerRadius: radius)
        edge.frame = bounds
        edge.path = path.cgPath

        let mask = CAShapeLayer()
        mask.path = path.cgPath
        sheen.mask = mask
        innerShadow.mask = mask
    }
}

struct GlassBackdrop: UIViewRepresentable {
    var cornerRadius: CGFloat
    var tint: Color = .white
    var tintAlpha: CGFloat = 0.12

    func makeUIView(context: Context) -> GlassBackdropView {
        GlassBackdropView(cornerRadius: cornerRadius, tint: UIColor(tint), tintAlpha: tintAlpha)
    }

    func updateUIView(_ uiView: GlassBackdropView, context: Context) {
        uiView.cornerRadius = cornerRadius
        uiView.apply(tint: UIColor(tint), alpha: tintAlpha)
        uiView.refreshEngine()
    }
}

extension View {
    /// 液态玻璃背景（带圆角裁剪）。
    func glassBackground(cornerRadius: CGFloat = 18, tint: Color = .white, tintAlpha: CGFloat = 0.12) -> some View {
        background(GlassBackdrop(cornerRadius: cornerRadius, tint: tint, tintAlpha: tintAlpha))
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}
