import Foundation

/// Injectable clock so status detection can be tested deterministically.
///
/// (Named `TimeSource` rather than `Clock` to avoid clashing with Swift's `Clock` protocol.)
public protocol TimeSource: AnyObject {
    func now() -> Date
}

/// Wall-clock time.
public final class SystemTimeSource: TimeSource {
    public init() {}
    public func now() -> Date { Date() }
}

/// A clock that only moves when told to. Used by tests and SwiftUI previews.
public final class ManualTimeSource: TimeSource {
    public private(set) var current: Date

    public init(_ start: Date = Date(timeIntervalSinceReferenceDate: 0)) {
        self.current = start
    }

    public func now() -> Date { current }

    public func advance(by seconds: TimeInterval) {
        current = current.addingTimeInterval(seconds)
    }

    public func set(_ date: Date) {
        current = date
    }
}
