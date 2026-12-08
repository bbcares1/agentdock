import AppKit
import Foundation

@MainActor
final class AppRuntime {
    static let shared = AppRuntime()
    var store: SessionStore?
    let notifications = NotificationDelegate()

    func handleNotification(action: String, sessionID: String?) {
        guard let store else {
            WindowActivator.focusMain()
            return
        }
        guard let sessionID, let id = UUID(uuidString: sessionID) else {
            WindowActivator.focusMain()
            return
        }
        switch action {
        case WaitingNotifier.approve:
            store.sendKey(.return, to: id)
        case WaitingNotifier.deny:
            store.sendKey(.escape, to: id)
        default:
            store.jump(to: id)
        }
    }
}

enum TerminalKey: String {
    case `return` = "\r"
    case escape = "\u{1B}"
}
