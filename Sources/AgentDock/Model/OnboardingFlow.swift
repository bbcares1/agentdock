import Foundation
import Observation
import AgentDockCore

/// Which launch screen the main window shows: welcome, permission check, or the main UI.
/// The decisions are `WelcomePolicy` and `LaunchFlowPolicy` in AgentDockCore.
@MainActor
@Observable
final class OnboardingFlow {
    private(set) var step: LaunchStep

    let permissions: PermissionCenter
    private let welcome: WelcomePreferences
    /// True when the permission screen was shown because a required permission was missing
    /// at launch (no welcome screen). It then moves on by itself once that is fixed. After the
    /// welcome screen the user reads the list and clicks Continue themselves.
    @ObservationIgnored private var advancesAutomatically = false

    init(live: Bool, permissions: PermissionCenter, defaults: UserDefaults = .standard) {
        let welcome = WelcomePreferences(defaults: defaults)
        let first = live
            ? LaunchFlowPolicy.firstStep(welcomeDue: welcome.shouldShowWelcome, gate: permissions.gate)
            : LaunchStep.main
        self.permissions = permissions
        self.welcome = welcome
        self.step = first
        self.advancesAutomatically = first == .permissions
        permissions.onChange = { [weak self] in
            self?.permissionsChanged()
        }
    }

    var isInMainUI: Bool { step == .main }

    func continueFromWelcome() {
        guard step == .welcome else { return }
        welcome.markCompleted()
        advancesAutomatically = false
        step = LaunchFlowPolicy.step(after: .welcome, gate: permissions.gate)
    }

    /// Continue / Skip on the permission screen. Does nothing while something required is missing.
    func continueFromPermissions() {
        guard step == .permissions else { return }
        step = LaunchFlowPolicy.step(after: .permissions, gate: permissions.gate)
    }

    private func permissionsChanged() {
        guard step == .permissions, advancesAutomatically, permissions.gate.canEnterMainUI else { return }
        step = .main
    }
}
