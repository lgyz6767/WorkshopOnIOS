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

public class UIColor {
    public init() {}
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

public class UIView {
    public init() {}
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
