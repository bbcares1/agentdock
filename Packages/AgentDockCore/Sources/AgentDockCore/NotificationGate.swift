import Foundation

public enum NotificationGate {
    /// A notification fires on the transition into waiting, unless the pause is still in the future.
    public static func shouldNotify(previous: SessionStatus, next: SessionStatus, pausedUntil: Date?, now: Date) -> Bool {
        guard next == .waiting, previous != .waiting else { return false }
        if let pausedUntil, pausedUntil > now { return false }
        return true
    }
}
