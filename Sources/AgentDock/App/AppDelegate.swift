import AppKit

/// AppKit hooks SwiftUI does not cover.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var keyboardMonitor: KeyboardShortcutMonitor?

    func applicationWillFinishLaunching(_ notification: Notification) {
        // A SwiftPM executable is not an .app bundle; without this it would get no Dock
        // icon and no menu bar when launched with `swift run`.
        NSApp.setActivationPolicy(.regular)
        // Before any window exists, so nothing flashes in the wrong theme.
        AppearanceController.applyStoredTheme()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.activate(ignoringOtherApps: true)
        // Touch the shared model early so the status timer and notification delegate are
        // installed before any notification response is delivered at launch.
        let model = AppModel.shared
        Task { await model.updates.checkAtLaunch() }
        // ⌘J and ⌘1–⌘9, ahead of the menus and of whatever view has keyboard focus.
        let monitor = KeyboardShortcutMonitor(model: model, quickNav: .shared)
        monitor.install()
        keyboardMonitor = monitor
    }

    /// Keep running when the main window is closed: the menu bar extra keeps watching.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        let model = AppModel.shared
        guard !flag, model.openMainWindow != nil else { return true }
        model.bringMainWindowForward()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppModel.shared.terminateAll()
        NSApp.dockTile.badgeLabel = nil
    }
}
