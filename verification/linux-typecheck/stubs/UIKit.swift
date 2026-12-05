@_exported import Foundation

public enum UIKeyboardType {
    case `default`, asciiCapable, numbersAndPunctuation, URL, numberPad, phonePad, namePhonePad,
         emailAddress, decimalPad, twitter, webSearch, asciiCapableNumberPad
}

public struct UITextContentType: Hashable {
    public static let name = UITextContentType()
    public static let username = UITextContentType()
    public static let password = UITextContentType()
    public static let emailAddress = UITextContentType()
    public static let telephoneNumber = UITextContentType()
    public init() {}
}

public class CALayer {
    public init() {}
    public var masksToBounds: Bool = false
    public var cornerRadius: CGFloat = 0
    public var cornerCurve: String = ""
    public var filters: [Any]? 
    public var sublayers: [CALayer] = []
    public func addSublayer(_ layer: CALayer) {}
    public func setValue(_ value: Any?, forKey key: String) {}
    public func responds(to selector: Any) -> Bool { false }
    public func isKind(of cls: AnyClass) -> Bool { false }
}

public class CAGradientLayer: CALayer {
    public var colors: [Any]?
    public var startPoint: CGPoint = .zero
    public var endPoint: CGPoint = .zero
    public var mask: CALayer?
    public var frame: CGRect = .zero
}

public class CAShapeLayer: CALayer {
    public var path: CGPath?
    public var fillColor: CGColor?
    public var strokeColor: CGColor?
    public var lineWidth: CGFloat = 0
    public var frame: CGRect = .zero
}

public class CAFilter: NSObject {
    public static func filterWithName(_ name: String) -> CAFilter? { nil }
    public func setValue(_ value: Any?, forKey key: String) {}
    public func responds(to selector: Any) -> Bool { false }
}

public class UIVisualEffect {
    public init() {}
}

public class UIBlurEffect: UIVisualEffect {
    public init(style: Int) { super.init() }
    public static let systemUltraThinMaterial = 7
}

public class UIVisualEffectView: UIView {
    public init(effect: UIVisualEffect?) { super.init() }
}

public class UIBezierPath {
    public init(roundedRect rect: CGRect, cornerRadius: CGFloat) {}
    public var cgPath: CGPath { CGPath() }
}

public class UIColor {
    public init() {}
    public convenience init(_ color: Any) { self.init() }
    public convenience init(white: CGFloat, alpha: CGFloat) { self.init() }
    public func withAlphaComponent(_ alpha: CGFloat) -> UIColor { self }
    public var cgColor: CGColor { CGColor() }
    public static let secondarySystemBackground = UIColor()
    public static let systemBackground = UIColor()
    public static let tertiarySystemBackground = UIColor()
    public static let tertiarySystemFill = UIColor()
    public static let secondarySystemFill = UIColor()
    public static let quaternarySystemFill = UIColor()
    public static let systemGray6 = UIColor()
    public static let label = UIColor()
    public static let clear = UIColor()
}

public class UIImage {
    public init() {}
    public convenience init?(contentsOf url: URL) { self.init() }
    public convenience init?(named name: String) { self.init() }
}

public class UIViewController {
    public init() {}
    public init(nibName: String?, bundle: Bundle?) {}
    public var view: UIView? 
    public func present(_ vc: UIViewController, animated: Bool, completion: (() -> Void)? = nil) {}
    public func dismiss(animated: Bool, completion: (() -> Void)? = nil) {}
}

public struct UIViewAutoresizing: OptionSet {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let flexibleWidth = UIViewAutoresizing(rawValue: 2)
    public static let flexibleHeight = UIViewAutoresizing(rawValue: 16)
}

public class CGColor {
    public init() {}
}

public class CGPath {
    public init() {}
}

public class UIView {
    public init() {}
    public class var layerClass: AnyClass { UIView.self }
    public var layer: CALayer = CALayer()
    public var backgroundColor: UIColor?
    public var isUserInteractionEnabled: Bool = true
    public var autoresizingMask: UIViewAutoresizing = []
    public var bounds: CGRect = .zero
    public var frame: CGRect = .zero
    public func addSubview(_ view: UIView) {}
    public func setNeedsLayout() {}
    public func layoutSubviews() {}
}

public class UIActivityViewController: UIViewController {
    public init(activityItems: [Any], applicationActivities: [Any]?) { super.init() }
}

public class UIApplication {
    public static let shared = UIApplication()
    public func open(_ url: URL, options: [String: Any] = [:], completionHandler: ((Bool) -> Void)? = nil) {}
    public func openSettingsURLString() -> String { "" }
}

public enum UIUserInterfaceStyle { case unspecified, light, dark }

public struct UIApplicationObject2 {}


public final class UIScreen {
    public static let main = UIScreen()
    public var bounds: CGRect = CGRect(x: 0, y: 0, width: 390, height: 844)
}


public struct UIImpactFeedbackStyle {
    public static let light = UIImpactFeedbackStyle()
    public static let medium = UIImpactFeedbackStyle()
    public static let heavy = UIImpactFeedbackStyle()
    public static let soft = UIImpactFeedbackStyle()
    public static let rigid = UIImpactFeedbackStyle()
}

public final class UIImpactFeedbackGenerator {
    public init(style: UIImpactFeedbackStyle) {}
    public func prepare() {}
    public func impactOccurred() {}
}
