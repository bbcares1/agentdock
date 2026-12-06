import AppKit
import Observation
import UserNotifications
import AgentDockCore

/// Reads and requests the permissions listed in `AppPermission` (today: notifications).
///
/// The permission screen and the Settings window call `refresh()` when they appear, when the
/// app becomes active again (e.g. back from System Settings), and on a light timer while the
/// permission screen is visible.
@MainActor
@Observable
final class PermissionCenter {
    private(set) var states: [AppPermission: PermissionState]

    /// Called after any state changed. Set by `OnboardingFlow`.
    @ObservationIgnored var onChange: (() -> Void)?

    /// False when running unbundled (`swift run`): `UNUserNotificationCenter` must not be used.
    let notificationsSupported: Bool
    private let isLive: Bool

    init(live: Bool) {
        self.isLive = live
        self.notificationsSupported = live && NotificationService.isSupportedEnvironment
        var initial: [AppPermission: PermissionState] = [:]
        for permission in AppPermission.allCases {
            initial[permission] = live ? .checking : .granted
        }
        if live && !notificationsSupported {
            initial[.notifications] = .unavailable
        }
        self.states = initial
        refresh()
    }

    // MARK: Derived state

    func state(of permission: AppPermission) -> PermissionState {
        states[permission] ?? .checking
    }

    var statuses: [PermissionStatus<AppPermission>] {
        AppPermission.allCases.map { PermissionStatus(id: $0, requirement: $0.requirement, state: state(of: $0)) }
    }

    var gate: PermissionGateDecision<AppPermission> {
        PermissionGate.evaluate(statuses)
    }

    /// Explanation shown under an `.unavailable` row.
    func unavailableReason(for permission: AppPermission) -> String {
        switch permission {
        case .notifications:
            return "AgentDock isn't running as an .app bundle (e.g. `swift run`), so macOS can't deliver its notifications. Build it with Scripts/make-app.sh to use them. Everything else works."
        }
    }

    // MARK: Refresh

    func refresh() {
        guard isLive, notificationsSupported else { return }
        // `[weak self]` on both closures: the outer one runs on a background queue and only
        // hands the weak reference to the MainActor hop, which does the actual state change.
        NotificationPermissionProbe.currentState { [weak self] state in
            Task { @MainActor [weak self] in
                self?.update(.notifications, to: state)
            }
        }
    }

    private func update(_ permission: AppPermission, to state: PermissionState) {
        guard states[permission] != state else { return }
        states[permission] = state
        onChange?()
    }

    // MARK: Actions

    /// "Go Enable": asks directly when macOS still allows it, otherwise opens System Settings.
    func enable(_ permission: AppPermission) {
        switch state(of: permission).action {
        case .request:
            request(permission)
        case .openSystemSettings:
            openSystemSettings(for: permission)
        case .none:
            break
        }
    }

    private func request(_ permission: AppPermission) {
        switch permission {
        case .notifications:
            guard notificationsSupported else { return }
            NotificationPermissionProbe.requestAuthorization { [weak self] in
                Task { @MainActor [weak self] in
                    self?.refresh()
                }
            }
        }
    }

    func openSystemSettings(for permission: AppPermission) {
        for string in permission.systemSettingsURLs(bundleIdentifier: Bundle.main.bundleIdentifier) {
            if let url = URL(string: string), NSWorkspace.shared.open(url) {
                return
            }
        }
    }
}

/// `UNUserNotificationCenter` calls, kept out of the main actor: their completion handlers run
/// on a background queue, so they only hand a plain `PermissionState` back to the caller.
enum NotificationPermissionProbe {
    static func currentState(_ completion: @escaping @Sendable (PermissionState) -> Void) {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            completion(state(for: settings.authorizationStatus))
        }
    }

    static func requestAuthorization(_ completion: @escaping @Sendable () -> Void) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            NotificationService.log.info("permission screen: authorization granted: \(granted, privacy: .public) error: \(String(describing: error), privacy: .public)")
            completion()
        }
    }

    static func state(for status: UNAuthorizationStatus) -> PermissionState {
        switch status {
        case .authorized:
            return .granted
        case .provisional:
            return .limited
        case .denied:
            return .denied
        case .notDetermined:
            return .notDetermined
        default:
            // `.ephemeral` (iOS App Clips) or a future status: usable, but not a full grant.
            // A plain `default` (not `@unknown default`) so no SDK-dependent exhaustiveness warning.
            return .limited
        }
    }
}
