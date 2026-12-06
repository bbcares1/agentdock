import AppKit
import AgentDockCore

/// Applies the Settings theme to the whole app.
///
/// `NSApp.appearance` is inherited by every window that doesn't set its own: the main window,
/// Settings, the menu bar extra's window and the quick-navigation panel. SwiftUI's
/// `colorScheme` follows each window's effective appearance, so system colors update
/// instantly. (`.preferredColorScheme(nil)` is not used: it doesn't reliably switch a window
/// back to following the system once a scheme has been forced.)
@MainActor
enum AppearanceController {
    static func apply(_ theme: AppTheme) {
        NSApp.appearance = nsAppearance(for: theme.appearance)
    }

    /// Called at launch, before any window is shown.
    static func applyStoredTheme(defaults: UserDefaults = .standard) {
        apply(AppTheme.load(from: defaults))
    }

    static func nsAppearance(for appearance: ThemeAppearance) -> NSAppearance? {
        switch appearance {
        case .followSystem:
            return nil
        case .light:
            return NSAppearance(named: .aqua)
        case .dark:
            return NSAppearance(named: .darkAqua)
        }
    }
}
