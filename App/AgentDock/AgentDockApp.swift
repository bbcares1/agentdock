import AgentDockCore
import SwiftUI
import UserNotifications

@main
struct AgentDockApp: App {
    @State private var store: SessionStore

    init() {
        let store = SessionStore()
        _store = State(initialValue: store)
        let runtime = AppRuntime.shared
        runtime.store = store
        let center = UNUserNotificationCenter.current()
        center.delegate = runtime.notifications
        WaitingNotifier.registerCategories()
    }

    var body: some Scene {
        Window("AgentDock", id: "main") {
            MainWindow(store: store)
                .frame(minWidth: 960, minHeight: 640)
        }
        .defaultSize(width: 1280, height: 840)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Session…") {
                    store.isPresentingNewSession = true
                    WindowActivator.focusMain()
                }
                .keyboardShortcut("n", modifiers: .command)
            }
            CommandMenu("Session") {
                Button("Jump to Waiting") { store.jumpToWaiting() }
                    .keyboardShortcut("j", modifiers: .command)
                    .disabled(store.counts.waiting == 0)
                Button("Restart") {
                    if let id = store.selection {
                        store.restart(id: id)
                    }
                }
                .disabled(store.selection == nil)
                Divider()
                ForEach(Array(store.sessions.prefix(9).enumerated()), id: \.element.id) { index, session in
                    Button(session.name) { store.jump(to: session.id) }
                        .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
                }
            }
        }

        MenuBarExtra {
            MenuBarPanel(store: store)
        } label: {
            MenuBarLabel(status: store.menuBarStatus, waitingCount: store.counts.waiting)
        }
        .menuBarExtraStyle(.window)
    }
}

#if DEBUG
#Preview("Main window") {
    MainWindow(store: PreviewSamples.store())
        .frame(width: 1200, height: 800)
}
#endif
