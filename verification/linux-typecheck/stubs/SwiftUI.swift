@_exported import Foundation
import Combine
@_exported import UIKit

@MainActor
@preconcurrency
public protocol View {
    associatedtype Body: View
    @ViewBuilder var body: Body { get }
}

extension Optional: View where Wrapped: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
}

extension Never: View {
    public var body: Never { fatalError() }
}

@resultBuilder
public struct ViewBuilder {
    public static func buildBlock() -> EmptyView { EmptyView() }
    public static func buildBlock<C: View>(_ c: C) -> C { c }
    public static func buildBlock<C0: View, C1: View>(_ c0: C0, _ c1: C1) -> TupleView<(C0, C1)> { TupleView((c0, c1)) }
    public static func buildBlock<C0: View, C1: View, C2: View>(_ c0: C0, _ c1: C1, _ c2: C2) -> TupleView<(C0, C1, C2)> { TupleView((c0, c1, c2)) }
    public static func buildBlock<C0: View, C1: View, C2: View, C3: View>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3) -> TupleView<(C0, C1, C2, C3)> { TupleView((c0, c1, c2, c3)) }
    public static func buildBlock<C0: View, C1: View, C2: View, C3: View, C4: View>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4) -> TupleView<(C0, C1, C2, C3, C4)> { TupleView((c0, c1, c2, c3, c4)) }
    public static func buildBlock<C0: View, C1: View, C2: View, C3: View, C4: View, C5: View>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5) -> TupleView<(C0, C1, C2, C3, C4, C5)> { TupleView((c0, c1, c2, c3, c4, c5)) }
    public static func buildBlock<C0: View, C1: View, C2: View, C3: View, C4: View, C5: View, C6: View>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6) -> TupleView<(C0, C1, C2, C3, C4, C5, C6)> { TupleView((c0, c1, c2, c3, c4, c5, c6)) }
    public static func buildBlock<C0: View, C1: View, C2: View, C3: View, C4: View, C5: View, C6: View, C7: View>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7) -> TupleView<(C0, C1, C2, C3, C4, C5, C6, C7)> { TupleView((c0, c1, c2, c3, c4, c5, c6, c7)) }
    public static func buildBlock<C0: View, C1: View, C2: View, C3: View, C4: View, C5: View, C6: View, C7: View, C8: View>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8) -> TupleView<(C0, C1, C2, C3, C4, C5, C6, C7, C8)> { TupleView((c0, c1, c2, c3, c4, c5, c6, c7, c8)) }
    public static func buildIf<C: View>(_ c: C?) -> C? { c }
    public static func buildOptional<C: View>(_ c: C?) -> C? { c }
    public static func buildEither<True: View, False: View>(first: True) -> _ConditionalContent<True, False> { _ConditionalContent(first) }
    public static func buildEither<True: View, False: View>(second: False) -> _ConditionalContent<True, False> { _ConditionalContent(second) }
    public static func buildExpression<C: View>(_ c: C) -> C { c }
    public static func buildExpression(_ s: String) -> Text { Text(s) }
    public static func buildLimitedAvailability<C: View>(_ c: C) -> AnyView { AnyView(c) }
}

public struct _ConditionalContent<True: View, False: View>: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    init(_ t: True) {}
    init(_ f: False) {}
}

public struct TupleView<T>: View {
    public let tuple: T
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(_ tuple: T) { self.tuple = tuple }
}

public struct EmptyView: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init() {}
}

public struct AnyView: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init<V: View>(_ view: V) {}
    public init<V: View>(erasing view: V) {}
}

// MARK: - Text / Image / shapes

public struct Text: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(_ s: String) {}
    public init<S: StringProtocol>(_ s: S) {}
    public init(verbatim: String) {}
}

public struct Image: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(systemName: String) {}
    public init(_ name: String) {}
    public static func systemName(_ name: String) -> Image { Image(systemName: name) }
}

public struct Label<Icon: View, Title: View>: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(@ViewBuilder title: () -> Title, @ViewBuilder icon: () -> Icon) {}
}

extension Label where Title == Text, Icon == Image {
    public init(_ title: String, systemImage: String) {}
    public init<S: StringProtocol>(_ title: S, systemImage: String) {}
    public init(_ title: String, image: String) {}
}

public struct Divider: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init() {}
}

public struct Spacer: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(minLength: CGFloat? = nil) {}
}

public struct Color: View, Hashable, Equatable {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(red: Double, green: Double, blue: Double, opacity: Double = 1) {}
    public init(white: Double, opacity: Double = 1) {}
    public init(hue: Double, saturation: Double, brightness: Double, opacity: Double = 1) {}
    public init(_ c: Color) {}
    public init(uiColor: UIColor) {}
    public static let clear = Color(white: 0)
    public static let black = Color(white: 0)
    public static let white = Color(white: 1)
    public static let gray = Color(white: 0.5)
    public static let red = Color(white: 0)
    public static let blue = Color(white: 0)
    public static let green = Color(white: 0)
    public static let orange = Color(white: 0)
    public static let yellow = Color(white: 0)
    public static let pink = Color(white: 0)
    public static let purple = Color(white: 0)
    public static let primary = Color(white: 0)
    public static let secondary = Color(white: 0)
    public static let accentColor = Color(white: 0)
    public func opacity(_ v: Double) -> Color { self }
}

public struct LinearGradient: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(gradient: Gradient, startPoint: UnitPoint, endPoint: UnitPoint) {}
    public init(colors: [Color], startPoint: UnitPoint = .top, endPoint: UnitPoint = .bottom) {}
}

public struct RadialGradient: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(gradient: Gradient, center: UnitPoint, startRadius: CGFloat, endRadius: CGFloat) {}
    public init(colors: [Color], center: UnitPoint = .center, startRadius: CGFloat = 0, endRadius: CGFloat) {}
}

public struct Gradient {
    public init(colors: [Color]) {}
}

public struct UnitPoint {
    public static let topLeading = UnitPoint()
    public static let bottomTrailing = UnitPoint()
    public static let top = UnitPoint()
    public static let bottom = UnitPoint()
    public static let center = UnitPoint()
    public static let leading = UnitPoint()
    public static let trailing = UnitPoint()
}

public struct RoundedRectangle: View, Shape {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(cornerRadius: CGFloat, style: RoundedCornerStyle = .circular) {}
}

public enum RoundedCornerStyle { case circular, continuous }

public protocol Shape: View {}

extension Shape {
    public func fill<S>(_ content: S, style: FillStyle = FillStyle()) -> some View { self }
    public func stroke<S>(_ content: S, lineWidth: CGFloat = 1) -> some View { self }
}

public struct Rectangle: View, Shape {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init() {}
}

public struct Capsule: View, Shape {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init() {}
}

public struct Circle: View, Shape {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init() {}
}

// MARK: - Layout containers

public struct VStack<Content: View>: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {}
}

public struct HStack<Content: View>: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {}
}

public struct ZStack<Content: View>: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(alignment: Alignment = .center, @ViewBuilder content: () -> Content) {}
}

public struct LazyVStack<Content: View>: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, pinnedViews: PinnedScrollableViews = PinnedScrollableViews(), @ViewBuilder content: () -> Content) {}
}

public struct LazyHStack<Content: View>: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {}
}

public struct PinnedScrollableViews: OptionSet {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
}

public struct ScrollView<Content: View>: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(_ axes: Axis = .vertical, showsIndicators: Bool = true, @ViewBuilder content: () -> Content) {}
}

public struct Axis: OptionSet {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let horizontal = Axis(rawValue: 1)
    public static let vertical = Axis(rawValue: 2)
}

public struct Group<Content: View>: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(@ViewBuilder content: () -> Content) {}
}

public struct ForEach<Data: RandomAccessCollection, ID: Hashable, Content: View>: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(_ data: Data, @ViewBuilder content: @escaping (Data.Element) -> Content) {}
    public init(_ data: Data, id: KeyPath<Data.Element, ID>, @ViewBuilder content: @escaping (Data.Element) -> Content) {}
}

extension ForEach where Data.Element: Identifiable, ID == Data.Element.ID {
    public init(_ data: Data, @ViewBuilder content: @escaping (Data.Element) -> Content) {}
}

extension ForEach {
    public func onDelete(perform action: ((IndexSet) -> Void)?) -> Self { self }
    public func onMove(perform action: ((IndexSet, Int) -> Void)?) -> Self { self }
}

public struct NavigationView<Content: View>: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(@ViewBuilder content: () -> Content) {}
}

public struct NavigationStack<Content: View>: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(@ViewBuilder content: () -> Content) {}
}

public struct NavigationLink<Label: View, Destination: View>: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(destination: Destination, @ViewBuilder label: () -> Label) {}
    public init(@ViewBuilder destination: () -> Destination, @ViewBuilder label: () -> Label) {}
}

extension NavigationLink where Label == Text {
    public init(_ title: String, destination: Destination) {}
    public init<S: StringProtocol>(_ title: S, @ViewBuilder destination: () -> Destination) {}
    public init<S: StringProtocol>(_ title: S, destination: Destination) {}
}

public struct TabView<Content: View>: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(selection: Binding<Int>? = nil, @ViewBuilder content: () -> Content) {}
}

public struct Form<Content: View>: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(@ViewBuilder content: () -> Content) {}
}

public struct List<Content: View>: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(@ViewBuilder content: () -> Content) {}
}

public struct Section<Parent: View, Content: View, Footer: View>: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(@ViewBuilder content: () -> Content) {}
}

extension Section {
    public init(@ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {}
    public init(header: Parent, @ViewBuilder content: () -> Content) {}
    public init(header: Parent, @ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {}
}

extension Section where Parent == EmptyView {
    public init(footer: Footer, @ViewBuilder content: () -> Content) {}
}

extension Section where Footer == EmptyView {
    public init(header: Parent, @ViewBuilder content: () -> Content) {}
}

extension Section where Parent == EmptyView, Footer == EmptyView {
    public init(@ViewBuilder content: () -> Content) {}
}

// MARK: - Controls

public struct Button<Label: View>: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(action: @escaping () -> Void, @ViewBuilder label: () -> Label) {}
}

public struct ButtonRole: Equatable {
    public static let destructive = ButtonRole()
    public static let cancel = ButtonRole()
    public init() {}
}

extension Button {
    public init(role: ButtonRole?, action: @escaping () -> Void, @ViewBuilder label: () -> Label) {}
}

extension Button where Label == Text {
    public init(_ title: String, role: ButtonRole?, action: @escaping () -> Void) {}
}

extension Button where Label == Text {
    public init(_ title: String, action: @escaping () -> Void) {}
    public init<S: StringProtocol>(_ title: S, action: @escaping () -> Void) {}
}

public struct TextField: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(_ title: String, text: Binding<String>) {}
    public init(_ title: String, text: Binding<String>, onEditingChanged: @escaping (Bool) -> Void = { _ in }, onCommit: @escaping () -> Void = {}) {}
}

public struct SecureField: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(_ title: String, text: Binding<String>) {}
    public init(_ title: String, text: Binding<String>, onCommit: @escaping () -> Void = {}) {}
}

public struct Stepper<Label: View>: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(value: Binding<Int>, in range: ClosedRange<Int>, step: Int = 1, @ViewBuilder label: () -> Label) {}
    public init(value: Binding<Int>, in range: ClosedRange<Int>, step: Int = 1, onEditingChanged: @escaping (Bool) -> Void = { _ in }, @ViewBuilder label: () -> Label) {}
}

extension Stepper where Label == Text {
    public init(_ title: String, value: Binding<Int>, in range: ClosedRange<Int>, step: Int = 1) {}
}

public struct Picker<Label: View, SelectionValue: Hashable, Content: View>: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {}
}

extension Picker where Label == Text {
    public init(_ title: String, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content) {}
}

public struct Toggle<Label: View>: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(isOn: Binding<Bool>, @ViewBuilder label: () -> Label) {}
}

public struct Link<Label: View>: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(destination: URL, @ViewBuilder label: () -> Label) {}
}

extension Link where Label == Text {
    public init(_ title: String, destination: URL) {}
}

public struct ProgressView<Label: View, ProgressValue: View>: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init() {}
}

extension ProgressView where Label == EmptyView, ProgressValue == EmptyView {
    public init() {}
}

extension ProgressView where Label == EmptyView, ProgressValue == EmptyView {
    public init(value: Double, total: Double = 1.0) {}
}

extension ProgressView where Label == Text, ProgressValue == EmptyView {
    public init(_ title: String) {}
    public init<S: StringProtocol>(_ title: S) {}
}

extension View {
    public func progressViewStyle<S>(_ s: S) -> Self { self }
}

public struct AsyncImage<Content: View>: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(url: URL?, @ViewBuilder content: @escaping (AsyncImagePhase) -> Content) {}
    public init(url: URL?, scale: CGFloat = 1) {}
}

extension AsyncImage where Content == AnyView {
    public init(url: URL?, scale: CGFloat = 1) {}
}

public enum AsyncImagePhase {
    case empty
    case success(Image)
    case failure(Error)
}

public struct GeometryReader<Content: View>: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(@ViewBuilder content: @escaping (GeometryProxy) -> Content) {}
}

public struct GeometryProxy {
    public var size: CGSize { .zero }
    public func frame(in space: CoordinateSpace) -> CGRect { .zero }
}

public enum CoordinateSpace { case global, local, named(String) }

public struct Alert {
    public struct Button {
        public static func destructive(_ t: Text, action: (() -> Void)? = nil) -> Button { Button() }
        public static func `default`(_ t: Text, action: (() -> Void)? = nil) -> Button { Button() }
        public static func cancel(_ t: Text? = nil, action: (() -> Void)? = nil) -> Button { Button() }
        public init() {}
    }
    public init(title: Text, message: Text? = nil, dismissButton: Button? = nil) {}
    public init(title: Text, message: Text? = nil, primaryButton: Button, secondaryButton: Button) {}
}

public struct ViewModifierContent<M>: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
}

public protocol ViewModifier {
    associatedtype Body: View
    typealias Content = ViewModifierContent<Self>
    @ViewBuilder func body(content: Content) -> Body
}

extension View {
    public func modifier<M: ViewModifier>(_ modifier: M) -> some View { self }
}

// MARK: - Values

public enum HorizontalAlignment { case leading, center, trailing }
public enum VerticalAlignment { case top, center, bottom, firstTextBaseline, lastTextBaseline }
public struct Alignment {
    public static let center = Alignment()
    public static let leading = Alignment()
    public static let trailing = Alignment()
    public static let top = Alignment()
    public static let bottom = Alignment()
    public static let topLeading = Alignment()
    public static let topTrailing = Alignment()
}

public struct Edge: OptionSet, Hashable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let top = Edge(rawValue: 1)
    public static let bottom = Edge(rawValue: 2)
    public static let leading = Edge(rawValue: 4)
    public static let trailing = Edge(rawValue: 8)
    public static let horizontal: Edge = [.leading, .trailing]
    public static let vertical: Edge = [.top, .bottom]
    public static let all: Edge = [.top, .bottom, .leading, .trailing]
}

public struct EdgeInsets {
    public init(top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat) {}
    public init() {}
    public static let zero = EdgeInsets()
}

// MARK: - Fonts

public struct Font {
    public static let largeTitle = Font()
    public static let title = Font()
    public static let title2 = Font()
    public static let title3 = Font()
    public static let headline = Font()
    public static let subheadline = Font()
    public static let body = Font()
    public static let callout = Font()
    public static let footnote = Font()
    public static let caption = Font()
    public static let caption2 = Font()
    public static func system(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font { Font() }
    public static func system(_ style: Font.TextStyle, design: Font.Design = .default) -> Font { Font() }
    public static func custom(_ name: String, size: CGFloat) -> Font { Font() }
    public func weight(_ w: Font.Weight) -> Font { self }
    public func bold() -> Font { self }
    public func monospacedDigit() -> Font { self }
    public enum Weight { case ultraLight, thin, light, regular, medium, semibold, bold, heavy, black }
    public enum Design { case `default`, serif, rounded, monospaced }
    public enum TextStyle { case largeTitle, title, headline, body, footnote, caption }
}

public struct FontWeight { public static let bold = FontWeight() }

public struct Animation {
    public static let easeOut = Animation()
    public static let easeInOut = Animation()
    public static let linear = Animation()
    public static let spring = Animation()
    public static func easeOut(duration: Double) -> Animation { Animation() }
    public static func easeInOut(duration: Double) -> Animation { Animation() }
    public static func linear(duration: Double) -> Animation { Animation() }
    public static func interpolatingSpring(stiffness: Double, damping: Double) -> Animation { Animation() }
    public static func interpolatingSpring(mass: Double, stiffness: Double, damping: Double, initialVelocity: Double = 0) -> Animation { Animation() }
    public static func interactiveSpring(response: Double, dampingFraction: Double, blendDuration: Double = 0) -> Animation { Animation() }
    public static func spring(response: Double, dampingFraction: Double, blendDuration: Double = 0) -> Animation { Animation() }
    public func speed(_ s: Double) -> Animation { self }
}

public func withAnimation<Result>(_ animation: Animation? = nil, _ body: () throws -> Result) rethrows -> Result { try body() }

// MARK: - Modifiers

extension View {
    public func font(_ f: Font) -> Self { self }
    public func fontWeight(_ w: Font.Weight?) -> Self { self }
    public func foregroundColor(_ c: Color?) -> Self { self }
    public func foregroundStyle<S>(_ s: S) -> Self { self }
    public func padding(_ e: EdgeInsets = EdgeInsets()) -> Self { self }
    public func padding(_ edges: Edge, _ length: CGFloat = 0) -> Self { self }
    public func padding(_ length: CGFloat) -> Self { self }
    public func padding(_ edges: Edge, _ length: CGFloat, _ extra: CGFloat) -> Self { self }
    public func frame(width: CGFloat? = nil, height: CGFloat? = nil, alignment: Alignment = .center) -> Self { self }
    public func frame(minWidth: CGFloat? = nil, idealWidth: CGFloat? = nil, maxWidth: CGFloat? = nil, minHeight: CGFloat? = nil, idealHeight: CGFloat? = nil, maxHeight: CGFloat? = nil, alignment: Alignment = .center) -> Self { self }
    public func frame(maxWidth: CGFloat? = nil, maxHeight: CGFloat? = nil, alignment: Alignment = .center) -> Self { self }
    public func frame(minWidth: CGFloat? = nil, maxWidth: CGFloat? = nil, minHeight: CGFloat? = nil, maxHeight: CGFloat? = nil, alignment: Alignment = .center) -> Self { self }
    public func background<B: View>(_ b: B, alignment: Alignment = .center) -> Self { self }
    public func background<S>(_ s: S) -> Self { self }
    public func overlay<O: View>(_ o: O, alignment: Alignment = .center) -> Self { self }
    public func overlay<O: View>(alignment: Alignment = .center, @ViewBuilder content: () -> O) -> Self { self }
    public func cornerRadius(_ r: CGFloat, antialiased: Bool = true) -> Self { self }
    public func clipShape<S>(_ shape: S, style: FillStyle = FillStyle()) -> Self { self }
    public func shadow(color: Color = .black, radius: CGFloat = 0, x: CGFloat = 0, y: CGFloat = 0) -> Self { self }
    public func opacity(_ v: Double) -> Self { self }
    public func offset(x: CGFloat = 0, y: CGFloat = 0) -> Self { self }
    public func offset(_ p: CGSize) -> Self { self }
    public func scaleEffect(_ s: CGFloat, anchor: UnitPoint = .center) -> Self { self }
    public func rotationEffect(_ a: Angle, anchor: UnitPoint = .center) -> Self { self }
    public func lineLimit(_ n: Int?) -> Self { self }
    public func lineLimit(_ r: ClosedRange<Int>) -> Self { self }
    public func multilineTextAlignment(_ a: TextAlignment) -> Self { self }
    public func fixedSize(horizontal: Bool = false, vertical: Bool = false) -> Self { self }
    public func position(x: CGFloat = 0, y: CGFloat = 0) -> Self { self }
    public func position(_ p: CGPoint) -> Self { self }
    public func blur(radius: CGFloat, opaque: Bool = false) -> Self { self }
    public func layoutPriority(_ v: Double) -> Self { self }
    public func ignoresSafeArea(_ edges: Edge = .all) -> Self { self }
    public func disabled(_ v: Bool) -> Self { self }
    public func redacted(reason: RedactionReasons) -> Self { self }
    public func textSelection<S>(_ s: S) -> Self { self }
    public func textCase(_ c: Text.Case?) -> Self { self }
    public func navigationTitle(_ s: String) -> some View { self }
    public func navigationTitle<S: StringProtocol>(_ s: S) -> some View { self }
    public func navigationBarTitleDisplayMode(_ m: NavigationBarItem.TitleDisplayMode) -> Self { self }
    public func navigationBarHidden(_ b: Bool) -> Self { self }
    public func toolbar<C: View>(@ViewBuilder content: () -> C) -> some View { self }
    public func toolbar<C: View, I>(content: C, for placement: I) -> some View { self }
    public func toolbarColorScheme(_ c: ColorScheme?, for bars: ToolbarPlacement) -> Self { self }
    public func tabItem<L: View>(@ViewBuilder label: () -> L) -> Self { self }
    public func badge(_ i: Int?) -> Self { self }
    public func badge(_ s: String?) -> Self { self }
    public func onTapGesture(count: Int = 1, perform: @escaping () -> Void) -> Self { self }
    public func onAppear(perform: (() -> Void)? = nil) -> Self { self }
    public func onDisappear(perform: (() -> Void)? = nil) -> Self { self }
    public func onChange<O: Equatable>(of value: O, perform: @escaping (O) -> Void) -> Self { self }
    public func sheet<C: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> C) -> some View { self }
    public func sheet<Item: Identifiable, C: View>(item: Binding<Item?>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (Item) -> C) -> some View { self }
    public func fullScreenCover<C: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> C) -> some View { self }
    public func alert<A: View>(_ title: String, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A) -> some View { self }
    public func alert(isPresented: Binding<Bool>, content: @escaping () -> Alert) -> some View { self }
    public func alert<A: View, M: View>(_ title: String, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View { self }
    public func confirmationDialog<A: View>(_ title: String, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A) -> some View { self }
    public func searchable(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: Text? = nil) -> some View { self }
    public func searchable(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: String) -> some View { self }
    public func refreshable(action: @escaping () async -> Void) -> Self { self }
    public func task(priority: TaskPriority = .userInitiated, _ action: @escaping () async -> Void) -> Self { self }
    public func task(id: some Equatable, priority: TaskPriority = .userInitiated, _ action: @escaping () async -> Void) -> Self { self }
    public func listRowInsets(_ e: EdgeInsets?) -> Self { self }
    public func listRowBackground<B: View>(_ b: B?) -> Self { self }
    public func listRowSeparator(_ v: Visibility, edges: Edge = .all) -> Self { self }
    public func swipeActions<T: View>(edge: Edge = .trailing, allowsFullSwipe: Bool = true, @ViewBuilder content: () -> T) -> Self { self }
    public func contextMenu<M: View>(@ViewBuilder menuItems: () -> M) -> Self { self }
    public func keyboardType(_ t: UIKeyboardType) -> Self { self }
    public func textContentType(_ t: UITextContentType?) -> Self { self }
    public func textInputAutocapitalization(_ a: TextInputAutocapitalization?) -> Self { self }
    public func autocapitalization(_ a: TextInputAutocapitalization?) -> Self { self }
    public func disableAutocorrection(_ b: Bool?) -> Self { self }
    public func submitLabel(_ l: SubmitLabel) -> Self { self }
    public func onSubmit(of triggers: SubmitTriggers = .text, _ action: @escaping () -> Void) -> Self { self }
    public func tint(_ c: Color?) -> Self { self }
    public func accentColor(_ c: Color?) -> Self { self }
    public func prefersCompactDatePickerStyle() -> Self { self }
    public func buttonStyle<S>(_ s: S) -> Self { self }
    public func buttonStyle(_ s: BorderedButtonStyle) -> Self { self }
    public func buttonStyle(_ s: PlainButtonStyle) -> Self { self }
    public func labelStyle<S>(_ s: S) -> Self { self }
    public func pickerStyle<S>(_ s: S) -> Self { self }
    public func listStyle<S>(_ s: S) -> Self { self }
    public func listStyle(_ s: PlainListStyle) -> Self { self }
    public func listStyle(_ s: InsetGroupedListStyle) -> Self { self }
    public func navigationViewStyle<S>(_ s: S) -> some View { self }
    public func navigationViewStyle(_ s: StackNavigationViewStyle) -> some View { self }
    public func environmentObject<T>(_ object: T) -> Self { self }
    public func environment<T>(_ keyPath: WritableKeyPath<EnvironmentValues, T>, _ value: T) -> Self { self }
    public func tag<V: Hashable>(_ tag: V) -> Self { self }
    public func id<V: Hashable>(_ v: V) -> Self { self }
    public func help(_ s: String) -> Self { self }
    public func imageScale(_ s: ImageScale) -> Self { self }
    public func resizable(capInsets: EdgeInsets = EdgeInsets(), resizingMode: Image.ResizingMode = .stretch) -> Self { self }
    public func aspectRatio(_ r: CGFloat? = nil, contentMode: ContentMode = .fit) -> Self { self }
    public func aspectRatio(_ size: CGSize, contentMode: ContentMode = .fit) -> Self { self }
    public func clipped() -> Self { self }
    public func contentShape<S>(_ shape: S) -> Self { self }
    public func hidden() -> Self { self }
    public func animation<A>(_ a: A?) -> Self { self }
    public func transition<A>(_ t: A?) -> Self { self }
}

public struct PlainListStyle { public static let plain = PlainListStyle() }
public struct InsetGroupedListStyle { public static let insetGrouped = InsetGroupedListStyle() }

public struct BorderedButtonStyle { public static let bordered = BorderedButtonStyle(); public static let borderedProminent = BorderedButtonStyle() }
public struct PlainButtonStyle {
    public init() {}
    public static let plain = PlainButtonStyle()
}

public struct StackNavigationViewStyle { public static let stack = StackNavigationViewStyle() }

public struct FillStyle { public init() {} }
public struct RedactionReasons: OptionSet {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let placeholder = RedactionReasons(rawValue: 1)
}
public enum TextAlignment { case leading, center, trailing }
public enum Visibility { case automatic, visible, hidden }
public enum ContentMode { case fit, fill }
public enum ImageScale { case small, medium, large }
public enum SubmitLabel { case done, go, send, join, next, `return`, search }
public struct SubmitTriggers: OptionSet {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let text = SubmitTriggers(rawValue: 1)
    public static let search = SubmitTriggers(rawValue: 2)
}
public struct TextInputAutocapitalization {
    public static let never = TextInputAutocapitalization()
    public static let words = TextInputAutocapitalization()
    public static let sentences = TextInputAutocapitalization()
    public static let characters = TextInputAutocapitalization()
    public init() {}
}
public enum SearchFieldPlacement { case automatic, navigationBarDrawer }
public struct Angle { public init(degrees: Double) {} }
public struct NavigationBarItem { public enum TitleDisplayMode { case automatic, inline, large } }
public enum ToolbarPlacement { case navigationBar, tabBar }
public enum ColorScheme { case light, dark }
public struct RedactionReasonsAlias {}

extension Text {
    public enum Case { case lowercase, uppercase }
    public func bold() -> Text { self }
    public func italic() -> Text { self }
    public func monospaced() -> Text { self }
    public func foregroundColor(_ c: Color?) -> Text { self }
    public func font(_ f: Font) -> Text { self }
    public func baselineOffset(_ o: CGFloat) -> Text { self }
}

extension Image {
    public enum ResizingMode { case stretch, tile }
    public func scaledToFill() -> Image { self }
    public func scaledToFit() -> Image { self }
}

// MARK: - Environment / Property wrappers

public protocol DynamicProperty {}

private final class StateBox<T> {
    var value: T
    init(_ value: T) { self.value = value }
}

@propertyWrapper
public struct State<Value>: DynamicProperty {
    private let box: StateBox<Value>
    public init(wrappedValue: Value) { self.box = StateBox(wrappedValue) }
    public init(initialValue: Value) { self.box = StateBox(initialValue) }
    public var wrappedValue: Value {
        get { box.value }
        nonmutating set { box.value = newValue }
    }
    public var projectedValue: Binding<Value> {
        Binding(get: { self.box.value }, set: { self.box.value = $0 })
    }
}

@propertyWrapper
public struct Binding<Value>: DynamicProperty {
    public init(get: @escaping () -> Value, set: @escaping (Value) -> Void) {}
    public init(wrappedValue: Value) {}
    public var wrappedValue: Value {
        get { fatalError() }
        nonmutating set {}
    }
    public var projectedValue: Binding<Value> { self }
}

@propertyWrapper
public struct StateObject<ObjectType: ObservableObject>: DynamicProperty {
    private let object: ObjectType
    public init(wrappedValue: @autoclosure @escaping () -> ObjectType) { self.object = wrappedValue() }
    public var wrappedValue: ObjectType { object }
    public var projectedValue: ObservedObject<ObjectType>.Wrapper { fatalError() }
}

@propertyWrapper
public struct ObservedObject<ObjectType: ObservableObject>: DynamicProperty {
    public init(wrappedValue: ObjectType) {}
    public var wrappedValue: ObjectType { fatalError() }
    public struct Wrapper {}
    public var projectedValue: Wrapper { Wrapper() }
}

@propertyWrapper
public struct EnvironmentObject<ObjectType: ObservableObject>: DynamicProperty {
    public init() {}
    public var wrappedValue: ObjectType { fatalError() }
}

@propertyWrapper
public struct Environment<Value>: DynamicProperty {
    public init(_ keyPath: KeyPath<EnvironmentValues, Value>) {}
    public var wrappedValue: Value { fatalError() }
}

@propertyWrapper
public struct AppStorage<Value>: DynamicProperty {
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) { self.wrappedValue = wrappedValue }
    public var wrappedValue: Value
}

public struct EnvironmentValues {
    public var presentationMode = Binding<PresentationMode>(wrappedValue: PresentationMode())
    public var dismissAction = DismissAction()
    public var colorScheme: ColorScheme = .light
    public var objectWillChange = ObservableObjectPublisher()
}

public struct DismissAction {
    public func callAsFunction() {}
}

public struct PresentationMode {
    public init() {}
    public var isPresented: Bool { false }
    public func dismiss() {}
}

public struct ObservedObjectWrapper {}

public struct WindowGroup<Content: View>: Scene {
    public init(@ViewBuilder content: () -> Content) {}
}

public protocol Scene {}
@MainActor
public protocol App {
    associatedtype Body: Scene
    @SceneBuilder var body: Body { get }
}

extension App {
    public static func main() {}
}

@resultBuilder
public struct SceneBuilder {
    public static func buildBlock<C: Scene>(_ c: C) -> C { c }
}

public struct UIViewControllerRepresentableContext<R> {
    public var coordinator: Any { fatalError() }
    public var environment: EnvironmentValues { EnvironmentValues() }
}

public protocol UIViewControllerRepresentable: View where Body == Never {
    associatedtype UIViewControllerType: UIViewController
    associatedtype Coordinator = Never
    typealias Context = UIViewControllerRepresentableContext<Self>
    func makeUIViewController(context: Context) -> UIViewControllerType
    func updateUIViewController(_ uiViewController: UIViewControllerType, context: Context)
}

extension UIViewControllerRepresentable {
    public func makeCoordinator() -> Coordinator { fatalError() }
    public var body: Never { fatalError() }
}

public protocol UIViewRepresentable: View where Body == Never {
    associatedtype UIViewType: UIView
    associatedtype Coordinator = Never
    typealias Context = UIViewControllerRepresentableContext<Self>
    func makeUIView(context: Context) -> UIViewType
    func updateUIView(_ uiView: UIViewType, context: Context)
}

extension UIViewRepresentable {
    public func makeCoordinator() -> Coordinator { fatalError() }
    public var body: Never { fatalError() }
}

// MARK: - Misc app APIs

public class UIApplicationObject {
    public static let shared = UIApplicationObject()
    public func open(_ url: URL) {}
}

public enum UserInterfaceSizeClass { case compact, regular }
public struct HorizontalSizeClassKey {}

extension ToolbarItemPlacement {
    public static let navigationBarLeading = ToolbarItemPlacement()
    public static let navigationBarTrailing = ToolbarItemPlacement()
    public static let principal = ToolbarItemPlacement()
}

public struct ToolbarItemPlacement {
    public init() {}
}

public struct ToolbarItem<Content: View>: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(placement: ToolbarItemPlacement, @ViewBuilder content: () -> Content) {}
}


// MARK: - 手势（静态检查用最小桩）

public struct DragGesture: Equatable {
    public struct Value: Equatable {
        public var translation: CGSize
        public var startLocation: CGPoint
        public var location: CGPoint
    }
    public var minimumDistance: CGFloat
    public init(minimumDistance: CGFloat = 10) { self.minimumDistance = minimumDistance }
}

public extension DragGesture {
    func onChanged(_ action: @escaping (Value) -> Void) -> DragGesture { self }
    func onEnded(_ action: @escaping (Value) -> Void) -> DragGesture { self }
}

public struct GestureMask {
    public static let all = GestureMask()
}

public struct AccessibilityTraits: OptionSet {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let isButton = AccessibilityTraits(rawValue: 1)
}

public extension View {
    func gesture<T>(_ g: T, including mask: GestureMask = .all) -> Self { self }
    func simultaneousGesture<T>(_ g: T, including mask: GestureMask = .all) -> Self { self }
    func scaleEffect(x: CGFloat = 1, y: CGFloat = 1, anchor: UnitPoint = .center) -> Self { self }
    func scaleEffect(_ s: CGSize, anchor: UnitPoint = .center) -> Self { self }
    func accessibilityAddTraits(_ t: AccessibilityTraits) -> Self { self }
    func animation<V: Equatable>(_ a: Animation?, value: V) -> Self { self }
}
