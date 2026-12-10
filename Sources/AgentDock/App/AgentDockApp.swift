import SwiftUI
import AppKit
import AgentDockCore

@main
@MainActor
struct AgentDockApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model: AppModel

    init() {
        // Notification Center can open a second app copy by bundle ID. Check before creating
        // the model so a duplicate never registers as the notification handler or shows a window.
        if let existing = Self.earlierRunningInstance() {
            NSApplication.shared.yieldActivation(to: existing)
            existing.unhide()
            existing.activate(from: .current, options: [])
            exit(EXIT_SUCCESS)
        }
        _model = State(initialValue: AppModel.shared)
    }

    private static func earlierRunningInstance() -> NSRunningApplication? {
        guard let bundleID = Bundle.main.bundleIdentifier,
              Bundle.main.bundleURL.pathExtension == "app"
        else { return nil }

        let current = NSRunningApplication.current
        // A direct executable launch has no Launch Services date. Prefer a registered app,
        // and otherwise use a stable order so simultaneous launches choose the same owner.
        func launchOrder(_ app: NSRunningApplication) -> (Date, pid_t) {
            (app.launchDate ?? .distantFuture, app.processIdentifier)
        }
        let candidates = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .filter { $0 != current && !$0.isTerminated && launchOrder($0) < launchOrder(current) }
        return candidates.min { launchOrder($0) < launchOrder($1) }
    }

    var body: some Scene {
        Window("AgentDock", id: MainWindowID.value) {
            // Welcome -> permission check -> sessions UI (see `OnboardingFlow`).
            RootView(model: model)
        }
        .defaultSize(width: 1180, height: 740)
        .commands {
            AgentDockCommands(model: model)
        }

        // AgentDock > Settings… (⌘,), added to the app menu by SwiftUI.
        Settings {
            SettingsView(permissions: model.permissions, updates: model.updates)
        }

        MenuBarExtra {
            MenuBarContentView(model: model)
        } label: {
            MenuBarLabel(model: model)
        }
        .menuBarExtraStyle(.window)
    }
}

/// File > New Session (⌘N), Open AgentDock (⌘O), and a Session menu: ⌘J quick navigation,
/// ⌥⌘J next waiting session, ⌘1–⌘9 to go to a session, ⇧⌘W to close one.
///
/// ⌘J and ⌘1–⌘9 are also handled by `KeyboardShortcutMonitor` before menus see them, so they
/// work the same whatever has keyboard focus (the terminal, the quick-navigation panel). These
/// menu items show the shortcuts and handle them when another window (e.g. Settings) is key.
///
/// No `.disabled(...)` driven by model state: the actions check it themselves, so a menu that
/// isn't refreshed can never leave a shortcut stuck in a disabled state.
@MainActor
struct AgentDockCommands: Commands {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Session…") {
                openWindow(id: MainWindowID.value)
                if model.isMainUIActive {
                    model.isShowingNewSession = true
                }
            }
            .keyboardShortcut("n", modifiers: .command)

            Button("Open AgentDock") {
                openWindow(id: MainWindowID.value)
                model.bringMainWindowForward()
            }
            .keyboardShortcut("o", modifiers: .command)
        }

        CommandMenu("Session") {
            Button("Go to Session…") {
                QuickNavController.shared.toggle()
            }
            .keyboardShortcut("j", modifiers: .command)

            Button("Jump to Next Waiting Session") {
                model.jumpToNextWaiting()
            }
            .keyboardShortcut("j", modifiers: [.command, .option])

            Divider()

            ForEach(1...QuickNavShortcuts.numberedCount, id: \.self) { digit in
                Button(title(forDigit: digit)) {
                    QuickNavController.shared.close()
                    model.selectSession(atShortcutDigit: digit)
                }
                .keyboardShortcut(KeyEquivalent(Character(String(digit))), modifiers: .command)
            }

            Divider()

            Button("Close Session") {
                if model.isMainUIActive, let id = model.selectedSessionID {
                    model.closeSession(id)
                }
            }
            .keyboardShortcut("w", modifiers: [.command, .shift])
        }
    }

    private func title(forDigit digit: Int) -> String {
        if let index = QuickNavShortcuts.index(forDigit: digit, itemCount: model.sessions.count) {
            return model.sessions[index].name
        }
        return "Session \(digit)"
    }
}
