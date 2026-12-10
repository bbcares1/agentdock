import SwiftUI
import AgentDockCore

/// AgentDock > Settings… (⌘,).
@MainActor
struct SettingsView: View {
    let permissions: PermissionCenter
    let updates: AppUpdates

    @AppStorage(AppTheme.defaultsKey) private var themeRawValue = AppTheme.fallback.rawValue
    @AppStorage(WelcomePreferences.showAtLaunchKey) private var showWelcomeAtLaunch = false

    var body: some View {
        Form {
            Section("About") {
                LabeledContent("Version", value: updates.installedVersion ?? "Development build")
                if let release = updates.availableRelease {
                    LabeledContent("Update available") {
                        Link("Version \(release.version)", destination: release.url)
                    }
                }
            }

            Section("Appearance") {
                // Segmented (NSSegmentedControl): each option is its own accessibility element
                // with its own frame. The `.radioGroup` style exposed all three as "Theme" at
                // the same position.
                Picker("Theme", selection: $themeRawValue) {
                    ForEach(AppTheme.allCases) { option in
                        Text(option.displayName)
                            .accessibilityLabel(Text(option.displayName))
                            .tag(option.rawValue)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section("Launch") {
                Toggle("Show welcome screen at launch", isOn: $showWelcomeAtLaunch)
                Text("The welcome screen and permission check always appear on first launch.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Permissions") {
                ForEach(AppPermission.allCases) { permission in
                    PermissionRow(permission: permission, permissions: permissions)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 520, height: 470)
        .onAppear {
            // A missing or garbage stored value shows (and becomes) "Follow System".
            let theme = AppTheme(storedValue: themeRawValue)
            if theme.rawValue != themeRawValue {
                themeRawValue = theme.rawValue
            }
        }
        .onChange(of: themeRawValue) { _, newValue in
            // Applies to every window right away.
            AppearanceController.apply(AppTheme(storedValue: newValue))
        }
        .permissionAutoRefresh(permissions)
    }
}

#if DEBUG
#Preview("Settings") {
    let model = PreviewData.model()
    SettingsView(permissions: model.permissions, updates: model.updates)
}
#endif
