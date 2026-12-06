import AppKit
import UserNotifications
import os

/// Posts "session needs you" notifications with Approve / Deny / Open actions, and
/// "session finished" notifications with an Open action.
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
    static let finishedCategoryIdentifier = "agentdock.finished"
    /// Immutable `String`, so the nonisolated notification callback can read it.
    /// Without `nonisolated`, the class's `@MainActor` isolation applies and Swift 6 rejects the read.
    nonisolated static let sessionIDKey = "sessionID"

    /// Invoked when the user clicks a notification or one of its buttons.
    var onAction: ((UUID, Action) -> Void)?

    nonisolated static let log = Logger(subsystem: "dev.local.agentdock", category: "notifications")

    /// True when running from a proper app bundle, so notifications can be used.
    let isSupported: Bool
    private var authorizationRequested = false

    /// True when the process is a real `.app` bundle with a bundle identifier. Also used by
    /// `PermissionCenter`, which must not touch `UNUserNotificationCenter` otherwise.
    static var isSupportedEnvironment: Bool {
        let bundle = Bundle.main
        return bundle.bundleIdentifier != nil && bundle.bundleURL.pathExtension == "app"
    }

    override init() {
        let bundle = Bundle.main
        self.isSupported = Self.isSupportedEnvironment
        super.init()
        Self.log.info("notifications supported: \(self.isSupported, privacy: .public) (bundle \(bundle.bundleIdentifier ?? "nil", privacy: .public) at \(bundle.bundleURL.path, privacy: .public))")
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
        let finished = UNNotificationCategory(
            identifier: Self.finishedCategoryIdentifier,
            actions: [open],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([category, finished])
    }

    /// Asks for permission once (the first time we have something to show).
    func requestAuthorizationIfNeeded() {
        guard isSupported, !authorizationRequested else { return }
        authorizationRequested = true
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            Self.log.info("authorization granted: \(granted, privacy: .public) error: \(String(describing: error), privacy: .public)")
        }
    }

    func postWaiting(sessionID: UUID, title: String, body: String) {
        post(sessionID: sessionID, title: title, body: body, category: Self.categoryIdentifier)
    }

    func postFinished(sessionID: UUID, title: String, body: String) {
        post(sessionID: sessionID, title: title, body: body, category: Self.finishedCategoryIdentifier)
    }

    /// One request id per session and kind: a newer banner of the same kind replaces the older
    /// one, and removing a stale "waiting" banner never removes a "done" one.
    private static func requestID(_ sessionID: UUID, category: String) -> String {
        "\(sessionID.uuidString).\(category)"
    }

    private func post(sessionID: UUID, title: String, body: String, category: String) {
        guard isSupported else { return }
        requestAuthorizationIfNeeded()
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.categoryIdentifier = category
        content.userInfo = [Self.sessionIDKey: sessionID.uuidString]
        content.threadIdentifier = sessionID.uuidString
        let request = UNNotificationRequest(identifier: Self.requestID(sessionID, category: category), content: content, trigger: nil)
        Self.log.info("posting \(category, privacy: .public) notification: \(title, privacy: .public) – \(body, privacy: .public)")
        UNUserNotificationCenter.current().add(request) { error in
            if let error {
                Self.log.error("posting failed: \(String(describing: error), privacy: .public)")
            }
        }
    }

    /// Removes the session's "waiting" banner (its question was answered).
    func removeWaitingNotification(for sessionID: UUID) {
        remove([Self.requestID(sessionID, category: Self.categoryIdentifier)])
    }

    /// Removes all of the session's banners.
    func removeNotifications(for sessionID: UUID) {
        remove([Self.categoryIdentifier, Self.finishedCategoryIdentifier].map { Self.requestID(sessionID, category: $0) })
    }

    private func remove(_ ids: [String]) {
        guard isSupported else { return }
        let center = UNUserNotificationCenter.current()
        center.removeDeliveredNotifications(withIdentifiers: ids)
        center.removePendingNotificationRequests(withIdentifiers: ids)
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
