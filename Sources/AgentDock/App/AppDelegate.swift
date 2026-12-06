import AppKit

/// AppKit hooks SwiftUI does not cover.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        // A SwiftPM executable is not an .app bundle; without this it would get no Dock
        // icon and no menu bar when launched with `swift run`.
        NSApp.setActivationPolicy(.regular)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.activate(ignoringOtherApps: true)
        // Touch the shared model early so the status timer and notification delegate are
        // installed before any notification response is delivered at launch.
        _ = AppModel.shared
    }

    /// Keep running when the main window is closed: the menu bar extra keeps watching.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            AppModel.shared.bringMainWindowForward()
        }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppModel.shared.terminateAll()
        NSApp.dockTile.badgeLabel = nil
    }
}
