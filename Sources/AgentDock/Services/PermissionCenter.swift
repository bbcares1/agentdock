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
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    private(set) var isRequestingAuthorization = false
    private(set) var showsDesktopAlerts = true

    init(live: Bool) {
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
            return "Run AgentDock.xcodeproj in Xcode or open the packaged AgentDock.app to enable macOS notifications."
        }
    }

    // MARK: Refresh

    func refresh() {
        guard notificationsSupported else { return }
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            guard !Task.isCancelled, let self else { return }
            self.showsDesktopAlerts = settings.alertSetting == .enabled && settings.alertStyle != .none
            self.update(.notifications, to: Self.state(for: settings.authorizationStatus))
        }
    }

    private func update(_ permission: AppPermission, to state: PermissionState) {
        guard states[permission] != state else { return }
        states[permission] = state
        onChange?()
    }

    // MARK: Actions

    func openSettings(for permission: AppPermission) {
        guard notificationsSupported, !isRequestingAuthorization else { return }
        guard state(of: permission).action != .request else {
            // macOS doesn't list a new app in Notifications until it asks for permission.
            isRequestingAuthorization = true
            Task { [weak self] in
                do {
                    _ = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
                } catch {
                    NotificationService.log.error("authorization request failed: \(String(describing: error), privacy: .public)")
                }
                self?.isRequestingAuthorization = false
                self?.refresh()
                self?.openSystemSettings(for: permission)
            }
            return
        }
        openSystemSettings(for: permission)
    }

    private func openSystemSettings(for permission: AppPermission) {
        for string in permission.systemSettingsURLs(bundleIdentifier: Bundle.main.bundleIdentifier) {
            if let url = URL(string: string), NSWorkspace.shared.open(url) {
                return
            }
        }
    }

    static func state(for authorization: UNAuthorizationStatus) -> PermissionState {
        switch authorization {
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
