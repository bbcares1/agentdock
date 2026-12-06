import Foundation

/// The state of one macOS permission, as shown on the permission screen.
public enum PermissionState: String, CaseIterable, Sendable {
    /// Not asked yet (status still being read).
    case checking
    case granted
    /// Granted with restrictions (e.g. notifications delivered quietly / provisional).
    case limited
    /// The user has never been asked.
    case notDetermined
    case denied
    /// Can't be used in this environment (e.g. notifications when running unbundled via
    /// `swift run`: no bundle identifier). The user can't fix this from inside the app.
    case unavailable

    public var displayName: String {
        switch self {
        case .checking: return "Checking…"
        case .granted: return "Granted"
        case .limited: return "Limited"
        case .notDetermined: return "Not requested yet"
        case .denied: return "Denied"
        case .unavailable: return "Unavailable"
        }
    }

    /// What the "Go Enable" button should do for this state.
    public var action: PermissionAction {
        switch self {
        case .notDetermined: return .request
        case .denied, .limited: return .openSystemSettings
        case .checking, .granted, .unavailable: return .none
        }
    }

    /// True when a required permission in this state must keep the user out of the main UI.
    /// `.unavailable` doesn't block: there is nothing the user could do about it.
    /// `.checking` blocks until the real status is known.
    public var blocksWhenRequired: Bool {
        switch self {
        case .checking, .notDetermined, .denied: return true
        case .granted, .limited, .unavailable: return false
        }
    }

    /// True when an optional permission in this state is worth pointing out (has a fix).
    public var isMissing: Bool {
        action != .none
    }
}

public enum PermissionAction: Equatable, Sendable {
    case none
    /// Ask directly with the system prompt (only possible before the first answer).
    case request
    /// The system won't prompt again: open the right System Settings pane.
    case openSystemSettings
}

public enum PermissionRequirement: String, Sendable {
    /// Blocks entry to the main UI until granted.
    case required
    /// Shown with a "Go Enable" button, but the user can continue without it.
    case optional
}

/// The permissions AgentDock actually uses.
///
/// Only notifications: AgentDock uses no Accessibility / AX APIs, no global hotkeys (its
/// keyboard shortcuts are menu items and an in-app `NSEvent` local monitor, which need no
/// permission), no screen recording and no Apple Events.
public enum AppPermission: String, CaseIterable, Identifiable, Sendable {
    case notifications

    public var id: String { rawValue }

    /// Notifications are optional: status colors, the Dock badge and the menu bar extra work
    /// without them, so refusing them must not lock the user out of their agents.
    public var requirement: PermissionRequirement {
        switch self {
        case .notifications: return .optional
        }
    }

    public var title: String {
        switch self {
        case .notifications: return "Notifications"
        }
    }

    public var purpose: String {
        switch self {
        case .notifications:
            return "Banners when a session is waiting for you, finishes, or fails while you're in another app."
        }
    }

    /// System Settings deep links to try, in order. The first one targets the app's own row.
    public func systemSettingsURLs(bundleIdentifier: String?) -> [String] {
        switch self {
        case .notifications:
            var urls: [String] = []
            if let bundleIdentifier, !bundleIdentifier.isEmpty {
                urls.append("x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(bundleIdentifier)")
            }
            urls.append("x-apple.systempreferences:com.apple.Notifications-Settings.extension")
            urls.append("x-apple.systempreferences:com.apple.preference.notifications")
            return urls
        }
    }
}

/// One permission's requirement and current state.
public struct PermissionStatus<ID: Hashable>: Hashable {
    public let id: ID
    public let requirement: PermissionRequirement
    public let state: PermissionState

    public init(id: ID, requirement: PermissionRequirement, state: PermissionState) {
        self.id = id
        self.requirement = requirement
        self.state = state
    }
}

/// Outcome of the permission gate.
public struct PermissionGateDecision<ID: Hashable>: Equatable {
    /// Required permissions that keep the user out of the main UI, in input order.
    public let blocking: [ID]
    /// Optional permissions that are missing and have a fix ("Go Enable"), in input order.
    public let recommended: [ID]

    public init(blocking: [ID], recommended: [ID]) {
        self.blocking = blocking
        self.recommended = recommended
    }

    public var canEnterMainUI: Bool { blocking.isEmpty }
    /// True when nothing needs the user's attention at all.
    public var isFullySatisfied: Bool { blocking.isEmpty && recommended.isEmpty }
}

public enum PermissionGate {
    public static func evaluate<ID: Hashable>(_ statuses: [PermissionStatus<ID>]) -> PermissionGateDecision<ID> {
        var blocking: [ID] = []
        var recommended: [ID] = []
        for status in statuses {
            switch status.requirement {
            case .required:
                if status.state.blocksWhenRequired {
                    blocking.append(status.id)
                }
            case .optional:
                if status.state.isMissing {
                    recommended.append(status.id)
                }
            }
        }
        return PermissionGateDecision(blocking: blocking, recommended: recommended)
    }
}
