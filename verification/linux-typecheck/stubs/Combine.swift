@_exported import Foundation

public protocol ObservableObject: AnyObject {
    associatedtype ObjectWillChangePublisher: Any = ObservableObjectPublisher
}

public final class ObservableObjectPublisher {
    public init() {}
    public func send() {}
}

public protocol Cancellable { func cancel() }
public final class AnyCancellable: Cancellable {
    public init() {}
    public init(_ cancel: @escaping () -> Void) {}
    public func cancel() {}
}

@propertyWrapper
public struct Published<Value> {
    public var wrappedValue: Value
    public init(initialValue: Value) { self.wrappedValue = initialValue }
    public init(wrappedValue: Value) { self.wrappedValue = wrappedValue }
    public var projectedValue: Published<Value> { self }
}
