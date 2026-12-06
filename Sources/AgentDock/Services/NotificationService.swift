import AppKit
import UserNotifications

/// Posts "session needs you" notifications with Approve / Deny / Open actions.
///
/// `UNUserNotificationCenter` only works inside a real `.app` bundle with a bundle identifier;
/// a bare `swift run` executable has none (and calling `.current()` there can crash). In that
/// case the service silently disables itself; the Dock badge and in-app highlights still work.
@MainActor
final class NotificationService: NSObject {
    enum Action: String {
        case approve = "agentdock.approve"
        case deny = "agentdock.deny"
        case open = "agentdock.open"
    }

    static let categoryIdentifier = "agentdock.waiting"
    static let sessionIDKey = "sessionID"

    /// Invoked when the user clicks a notification or one of its buttons.
    var onAction: ((UUID, Action) -> Void)?

    /// True when running from a proper app bundle, so notifications can be used.
    let isSupported: Bool
    private var authorizationRequested = false

    override init() {
        let bundle = Bundle.main
        self.isSupported = bundle.bundleIdentifier != nil && bundle.bundleURL.pathExtension == "app"
        super.init()
        guard isSupported else { return }

        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let approve = UNNotificationAction(identifier: Action.approve.rawValue, title: "Approve", options: [])
        let deny = UNNotificationAction(identifier: Action.deny.rawValue, title: "Deny", options: [])
        let open = UNNotificationAction(identifier: Action.open.rawValue, title: "Open", options: [.foreground])
        let category = UNNotificationCategory(
            identifier: Self.categoryIdentifier,
            actions: [approve, deny, open],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([category])
    }

    /// Asks for permission once (the first time we have something to show).
    func requestAuthorizationIfNeeded() {
        guard isSupported, !authorizationRequested else { return }
        authorizationRequested = true
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    func postWaiting(sessionID: UUID, title: String, body: String) {
        guard isSupported else { return }
        requestAuthorizationIfNeeded()
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.categoryIdentifier = Self.categoryIdentifier
        content.userInfo = [Self.sessionIDKey: sessionID.uuidString]
        content.threadIdentifier = sessionID.uuidString
        // Reusing the session ID as the request ID replaces an older banner for the same session.
        let request = UNNotificationRequest(identifier: sessionID.uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request) { _ in }
    }

    func removeNotifications(for sessionID: UUID) {
        guard isSupported else { return }
        let center = UNUserNotificationCenter.current()
        center.removeDeliveredNotifications(withIdentifiers: [sessionID.uuidString])
        center.removePendingNotificationRequests(withIdentifiers: [sessionID.uuidString])
    }

    fileprivate func handle(sessionIDString: String?, actionIdentifier: String) {
        guard let sessionIDString, let id = UUID(uuidString: sessionIDString) else { return }
        let action: Action
        switch actionIdentifier {
        case Action.approve.rawValue: action = .approve
        case Action.deny.rawValue: action = .deny
        default: action = .open // default tap on the banner, or "Open"
        }
        onAction?(id, action)
    }
}

extension NotificationService: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        // We only post when the user is not looking at that session, so show it even if active.
        completionHandler([.banner, .sound])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let sessionIDString = response.notification.request.content.userInfo[NotificationService.sessionIDKey] as? String
        let actionIdentifier = response.actionIdentifier
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                self?.handle(sessionIDString: sessionIDString, actionIdentifier: actionIdentifier)
            }
        }
        completionHandler()
    }
}
