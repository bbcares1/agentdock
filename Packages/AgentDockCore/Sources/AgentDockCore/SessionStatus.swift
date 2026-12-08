import Foundation

/// What an agent session is doing, in the order the menu-bar light uses.
///
/// Red outranks orange, orange outranks blue, and green is the calm state.
public enum SessionStatus: String, Codable, CaseIterable, Sendable, Equatable {
    case error
    case waiting
    case working
    case done

    /// Most urgent state first. An empty list is `.done` (nothing needs attention).
    public static func mostUrgent<S: Sequence>(_ statuses: S) -> SessionStatus where S.Element == SessionStatus {
        let order: [SessionStatus] = [.error, .waiting, .working, .done]
        var best = SessionStatus.done
        var bestIndex = order.count
        for status in statuses {
            guard let index = order.firstIndex(of: status) else { continue }
            if index < bestIndex {
                best = status
                bestIndex = index
            }
        }
        return best
    }
}

public struct StatusCounts: Equatable, Sendable {
    public var working: Int
    public var waiting: Int
    public var done: Int
    public var error: Int

    public init(working: Int = 0, waiting: Int = 0, done: Int = 0, error: Int = 0) {
        self.working = working
        self.waiting = waiting
        self.done = done
        self.error = error
    }

    public init<S: Sequence>(_ statuses: S) where S.Element == SessionStatus {
        var counts = StatusCounts()
        for status in statuses {
            switch status {
            case .working: counts.working += 1
            case .waiting: counts.waiting += 1
            case .done: counts.done += 1
            case .error: counts.error += 1
            }
        }
        self = counts
    }

    public var total: Int { working + waiting + done + error }
}

/// Whether the child process is alive. Exit code `nil` means it ended from a signal or a launch failure.
public enum ProcessLiveness: Equatable, Sendable {
    case notStarted
    case running
    case exited(code: Int32?)
}
