import Foundation

/// What the main window shows during launch.
public enum LaunchStep: String, Equatable, Sendable {
    case welcome
    case permissions
    case main
}

/// When to show the welcome screen.
///
/// Policy: always on first run (and once more whenever `currentVersion` is raised because the
/// onboarding changed). After that, only if the user turned on "Show welcome screen at
/// launch" in Settings (off by default). AgentDock is a tool you reopen many times a day; a
/// splash screen on every launch would only be in the way.
public enum WelcomePolicy {
    /// Bump when the welcome / permission onboarding changes enough to show it again.
    public static let currentVersion = 1

    /// - Parameters:
    ///   - completedVersion: the onboarding version the user last finished, nil if never.
    ///   - showAtLaunch: the Settings toggle.
    public static func shouldShow(completedVersion: Int?, currentVersion: Int = currentVersion, showAtLaunch: Bool) -> Bool {
        if showAtLaunch {
            return true
        }
        guard let completedVersion else { return true }
        return completedVersion < currentVersion
    }
}

/// `UserDefaults`-backed welcome state.
public struct WelcomePreferences {
    public static let completedVersionKey = "welcomeCompletedVersion"
    /// Also bound with `@AppStorage` in the Settings window.
    public static let showAtLaunchKey = "showWelcomeAtLaunch"

    public let defaults: UserDefaults
    public let currentVersion: Int

    public init(defaults: UserDefaults, currentVersion: Int = WelcomePolicy.currentVersion) {
        self.defaults = defaults
        self.currentVersion = currentVersion
    }

    /// Nil if the welcome screen was never completed (or the stored value isn't a number).
    public var completedVersion: Int? {
        defaults.object(forKey: Self.completedVersionKey) as? Int
    }

    public var showAtLaunch: Bool {
        get { defaults.bool(forKey: Self.showAtLaunchKey) }
        nonmutating set { defaults.set(newValue, forKey: Self.showAtLaunchKey) }
    }

    public var shouldShowWelcome: Bool {
        WelcomePolicy.shouldShow(completedVersion: completedVersion, currentVersion: currentVersion, showAtLaunch: showAtLaunch)
    }

    /// Called when the user clicks Continue on the welcome screen.
    public func markCompleted() {
        defaults.set(currentVersion, forKey: Self.completedVersionKey)
    }
}

/// launch -> (welcome) -> (permissions) -> main.
///
/// - The welcome screen is always followed by the permission screen: it's the onboarding
///   walkthrough, so the user sees what AgentDock uses even when everything is fine.
/// - Without the welcome screen, the permission screen only appears when a required
///   permission is missing; otherwise the app opens straight into the main UI.
/// - The permission screen leads to the main UI only once nothing required is missing.
public enum LaunchFlowPolicy {
    public static func firstStep<ID>(welcomeDue: Bool, gate: PermissionGateDecision<ID>) -> LaunchStep {
        if welcomeDue {
            return .welcome
        }
        return gate.canEnterMainUI ? .main : .permissions
    }

    public static func step<ID>(after current: LaunchStep, gate: PermissionGateDecision<ID>) -> LaunchStep {
        switch current {
        case .welcome:
            return .permissions
        case .permissions, .main:
            return gate.canEnterMainUI ? .main : .permissions
        }
    }
}
