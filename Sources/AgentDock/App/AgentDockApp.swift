import SwiftUI
import AppKit
import AgentDockCore

@main
@MainActor
struct AgentDockApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel.shared

    var body: some Scene {
        Window("AgentDock", id: MainWindowID.value) {
            MainWindowView(model: model)
        }
        .defaultSize(width: 1180, height: 740)
        .commands {
            AgentDockCommands(model: model)
        }

        MenuBarExtra {
            MenuBarContentView(model: model)
        } label: {
            MenuBarLabel(model: model)
        }
        .menuBarExtraStyle(.window)
    }
}

/// File > New Session (⌘N), Window > Open AgentDock (⌘O), and a Session menu with
/// ⌘1–⌘9 to select tabs and ⌘J to jump to the next waiting session.
@MainActor
struct AgentDockCommands: Commands {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Session…") {
                openWindow(id: MainWindowID.value)
                model.isShowingNewSession = true
            }
            .keyboardShortcut("n", modifiers: .command)

            Button("Open AgentDock") {
                openWindow(id: MainWindowID.value)
                model.bringMainWindowForward()
            }
            .keyboardShortcut("o", modifiers: .command)
        }

        CommandMenu("Session") {
            Button("Jump to Next Waiting Session") {
                model.jumpToNextWaiting()
            }
            .keyboardShortcut("j", modifiers: .command)

            Divider()

            ForEach(0..<9, id: \.self) { index in
                Button(title(forIndex: index)) {
                    model.selectSession(atIndex: index)
                }
                .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
            }

            Divider()

            Button("Close Session") {
                if let id = model.selectedSessionID {
                    model.closeSession(id)
                }
            }
            .keyboardShortcut("w", modifiers: [.command, .shift])
        }
    }

    private func title(forIndex index: Int) -> String {
        if index < model.sessions.count {
            return model.sessions[index].name
        }
        return "Session \(index + 1)"
    }
}
