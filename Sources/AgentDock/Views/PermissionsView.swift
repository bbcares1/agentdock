import SwiftUI
import AppKit
import AgentDockCore

/// Permission check after the welcome screen (or at launch when something required is
/// missing). Required permissions keep the Continue button disabled; optional ones can be
/// skipped.
///
/// The statuses refresh when the screen appears, when AgentDock becomes active again (e.g.
/// after the user changed something in System Settings) and every 2 seconds while it is shown.
@MainActor
struct PermissionsView: View {
    let permissions: PermissionCenter
    let onboarding: OnboardingFlow

    var body: some View {
        let gate = permissions.gate
        VStack(spacing: 22) {
            Spacer()
            VStack(spacing: 6) {
                Image(systemName: "checkmark.shield")
                    .font(.system(size: 40))
                    .foregroundStyle(Color.accentColor)
                Text("Permissions")
                    .font(.largeTitle.weight(.semibold))
                Text(subtitle(gate))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 480)
            }

            VStack(spacing: 10) {
                ForEach(AppPermission.allCases) { permission in
                    PermissionRow(permission: permission, permissions: permissions)
                }
            }
            .frame(maxWidth: 560)

            HStack(spacing: 12) {
                Button("Check Again") {
                    permissions.refresh()
                }
                .controlSize(.large)

                Button {
                    onboarding.continueFromPermissions()
                } label: {
                    Text(continueTitle(gate))
                        .frame(minWidth: 120)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .disabled(!gate.canEnterMainUI)
            }
            if !gate.canEnterMainUI {
                Text("Grant the required permissions above to continue.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .frame(minWidth: 820, minHeight: 520)
        .background(.background)
        .permissionAutoRefresh(permissions, every: 2)
    }

    private func subtitle(_ gate: PermissionGateDecision<AppPermission>) -> String {
        if !gate.canEnterMainUI {
            return "AgentDock needs the permissions marked Required before it can start."
        }
        if permissions.state(of: .notifications) == .granted {
            return "Notifications are enabled."
        }
        return "You can continue without enabling notifications."
    }

    private func continueTitle(_ gate: PermissionGateDecision<AppPermission>) -> String {
        gate.recommended.isEmpty ? "Continue" : "Skip for Now"
    }
}

/// One permission: icon, name, purpose, Required / Optional, status, and a settings shortcut.
/// Also used in the Settings window.
@MainActor
struct PermissionRow: View {
    let permission: AppPermission
    let permissions: PermissionCenter

    var body: some View {
        let state = permissions.state(of: permission)
        if permissions.notificationsSupported {
            Button {
                permissions.openSettings(for: permission)
            } label: {
                card(state: state, showsSettingsLink: true)
            }
            .buttonStyle(.plain)
            .disabled(state == .checking || permissions.isRequestingAuthorization)
            .accessibilityLabel("\(permission.title), \(state.displayName)")
            .accessibilityHint("Open AgentDock’s notification settings in macOS")
            .help(state == .notDetermined
                ? "macOS will ask for permission before opening Notification Settings"
                : "Open AgentDock’s notification settings in macOS")
        } else {
            card(state: state, showsSettingsLink: false)
        }
    }

    private func card(state: PermissionState, showsSettingsLink: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(Color.accentColor)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(permission.title)
                        .font(.headline)
                    RequirementBadge(requirement: permission.requirement)
                }
                Text(permission.purpose)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if state == .unavailable {
                    Text(permissions.unavailableReason(for: permission))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if state == .limited || (state == .granted && !permissions.showsDesktopAlerts) {
                    Text("Enable desktop alerts for AgentDock in System Settings to see banners.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 6) {
                PermissionStateLabel(state: state)
                if showsSettingsLink {
                    Label("Open Notification Settings", systemImage: "arrow.up.right")
                        .font(.caption)
                        .foregroundStyle(Color.accentColor)
                }
            }
        }
        .padding(14)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
        .contentShape(Rectangle())
    }

    private var symbol: String {
        switch permission {
        case .notifications: return "bell.badge"
        }
    }
}

struct RequirementBadge: View {
    let requirement: PermissionRequirement

    var body: some View {
        let isRequired = requirement == .required
        Text(isRequired ? "Required" : "Optional")
            .font(.caption.weight(.semibold))
            .foregroundStyle(isRequired ? Color.red : Color.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background((isRequired ? Color.red : Color.secondary).opacity(0.14), in: Capsule())
    }
}

struct PermissionStateLabel: View {
    let state: PermissionState

    var body: some View {
        HStack(spacing: 5) {
            if state == .checking {
                ProgressView()
                    .controlSize(.small)
            } else {
                Image(systemName: symbol)
                    .foregroundStyle(color)
            }
            Text(state.displayName)
                .font(.callout.weight(.medium))
        }
    }

    private var symbol: String {
        switch state {
        case .granted: return "checkmark.circle.fill"
        case .limited: return "exclamationmark.circle.fill"
        case .notDetermined: return "questionmark.circle"
        case .denied: return "xmark.circle.fill"
        case .unavailable: return "minus.circle"
        case .checking: return "circle.dotted"
        }
    }

    private var color: Color {
        switch state {
        case .granted: return .green
        case .limited: return .yellow
        case .notDetermined: return .secondary
        case .denied: return .red
        case .unavailable, .checking: return .secondary
        }
    }
}

extension View {
    /// Refreshes `permissions` on appear, whenever the app becomes active, and (if `interval`
    /// is given) periodically while the view is on screen.
    @MainActor
    func permissionAutoRefresh(_ permissions: PermissionCenter, every interval: TimeInterval? = nil) -> some View {
        self
            .onAppear {
                permissions.refresh()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                permissions.refresh()
            }
            .task {
                guard let interval else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
                    if Task.isCancelled { break }
                    permissions.refresh()
                }
            }
    }
}

#if DEBUG
#Preview("Permissions") {
    PermissionsView(permissions: PreviewData.model().permissions, onboarding: PreviewData.model().onboarding)
        .frame(width: 900, height: 600)
}
#endif
