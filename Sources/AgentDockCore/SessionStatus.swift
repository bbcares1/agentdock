import Foundation

/// The coarse state of one agent session, as shown by the status dot.
///
/// Colors (applied in the app layer): working = blue, waiting = orange,
/// idle / done = green, error = red.
public enum SessionStatus: String, CaseIterable, Hashable, Codable {
    /// Output is streaming (or was very recently): the agent is busy.
    case working
    /// Output went quiet and the screen looks like a prompt / question: the agent needs you.
    case waiting
    /// Output went quiet for a long time without a recognisable prompt.
    case idle
    /// The process exited with status 0.
    case done
    /// The process exited with a non-zero status, was killed by a signal, or failed to start.
    case error

    /// Higher is more urgent. Used for the menu bar light ("most urgent state wins")
    /// and for sorting. Order: error > waiting > working > idle/done.
    public var urgency: Int {
        switch self {
        case .error: return 4
        case .waiting: return 3
        case .working: return 2
        case .idle: return 1
        case .done: return 0
        }
    }

    public var displayName: String {
        switch self {
        case .working: return "Working"
        case .waiting: return "Waiting"
        case .idle: return "Idle"
        case .done: return "Done"
        case .error: return "Error"
        }
    }

    /// True once the underlying process has exited.
    public var isFinished: Bool {
        self == .done || self == .error
    }
}

/// Aggregated counts across all sessions (status bar, menu bar chips, Dock badge).
public struct StatusSummary: Equatable {
    public private(set) var counts: [SessionStatus: Int]

    public init<S: Sequence>(_ statuses: S) where S.Element == SessionStatus {
        var counts: [SessionStatus: Int] = [:]
        for status in statuses {
            counts[status, default: 0] += 1
        }
        self.counts = counts
    }

    public func count(_ status: SessionStatus) -> Int {
        counts[status, default: 0]
    }

    public var total: Int {
        counts.values.reduce(0, +)
    }

    /// The most urgent status present, or nil when there are no sessions.
    public var mostUrgent: SessionStatus? {
        counts.filter { $0.value > 0 }.keys.max { $0.urgency < $1.urgency }
    }

    /// Text for the Dock badge: the number of sessions waiting for the user, or nil for no badge.
    public var dockBadgeLabel: String? {
        let waiting = count(.waiting)
        return waiting > 0 ? String(waiting) : nil
    }
}
