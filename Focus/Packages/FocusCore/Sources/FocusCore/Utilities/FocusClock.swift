import Foundation

/// Injectable clock abstraction for deterministic time-based testing.
public protocol FocusClock: Sendable {
    var now: Date { get }
}

/// Production clock backed by the system wall clock.
public struct SystemFocusClock: FocusClock {
    public init() {}

    public var now: Date {
        Date()
    }
}
