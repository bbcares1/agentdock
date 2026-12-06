import AppKit
import AgentDockCore

/// Handles ⌘J, ⌘1–⌘9 and the quick-navigation panel's keys with an `NSEvent` local monitor.
///
/// Local monitors run inside `NSApplication.sendEvent(_:)` before the event is dispatched, so
/// they come before key-equivalent matching in the window and the main menu and before the
/// focused view's `keyDown`. That makes these shortcuts independent of the first responder
/// (normally the SwiftTerm terminal view) and of any other menu item that might claim the
/// same key equivalent. A local monitor needs no Accessibility permission, and it only sees
/// AgentDock's own events.
///
/// Scope: ⌘J and ⌘1–⌘9 are taken over only in the main window and the quick-navigation panel;
/// in other windows (Settings, a New Session sheet) they fall through to the menu items.
@MainActor
final class KeyboardShortcutMonitor {
    private let model: AppModel
    private let quickNav: QuickNavController
    private var token: Any?

    init(model: AppModel, quickNav: QuickNavController) {
        self.model = model
        self.quickNav = quickNav
    }

    func install() {
        guard token == nil else { return }
        token = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            // Local monitors are always called on the main thread.
            let handled = MainActor.assumeIsolated {
                self?.handle(event) ?? false
            }
            return handled ? nil : event
        }
    }

    private enum KeyCode {
        static let returnKey: UInt16 = 36
        static let keypadEnter: UInt16 = 76
        static let escape: UInt16 = 53
        static let downArrow: UInt16 = 125
        static let upArrow: UInt16 = 126
    }

    /// True when the event was consumed.
    private func handle(_ event: NSEvent) -> Bool {
        guard model.isMainUIActive else { return false }
        let window = event.window
        let inPanel = quickNav.isPanel(window)
        let inMain = model.isMainWindow(window)
        guard inPanel || inMain else { return false }

        // Shift / Control / Option / Command only; Caps Lock, and the numeric-pad and function
        // flags that arrow keys carry, don't matter here.
        let modifiers = event.modifierFlags
            .intersection(.deviceIndependentFlagsMask)
            .intersection([.shift, .control, .option, .command])

        if inPanel, modifiers.isEmpty, handlePanelKey(event) {
            return true
        }
        guard modifiers == .command else { return false }

        let characters = event.charactersIgnoringModifiers?.lowercased()
        if characters == "j" {
            if !event.isARepeat {
                quickNav.toggle()
            }
            return true
        }
        if inPanel, characters == "w" {
            quickNav.close()
            return true
        }
        if let digit = QuickNavShortcuts.digit(forKeyCharacters: characters, keyCode: event.keyCode) {
            quickNav.close()
            if !model.selectSession(atShortcutDigit: digit) {
                NSSound.beep()
            }
            // Consumed even when there is no such session, so the terminal never sees ⌘digit.
            return true
        }
        return false
    }

    private func handlePanelKey(_ event: NSEvent) -> Bool {
        switch event.keyCode {
        case KeyCode.downArrow:
            quickNav.moveHighlight(by: 1)
        case KeyCode.upArrow:
            quickNav.moveHighlight(by: -1)
        case KeyCode.returnKey, KeyCode.keypadEnter:
            quickNav.openHighlighted()
        case KeyCode.escape:
            quickNav.close()
        default:
            return false
        }
        return true
    }
}
