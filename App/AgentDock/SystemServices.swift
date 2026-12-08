import AgentDockCore
import AppKit
import Foundation
import UserNotifications

enum DockBadge {
    static func update(waitingCount: Int) {
        NSApp.dockTile.badgeLabel = waitingCount > 0 ? "\(waitingCount)" : nil
    }
}

enum WindowActivator {
    @MainActor
    static func focusMain() {
        NSApp.activate(ignoringOtherApps: true)
        for window in NSApp.windows where window.canBecomeMain {
            window.makeKeyAndOrderFront(nil)
            return
        }
    }
}

enum FolderPicker {
    @MainActor
    static func choose(startingAt path: String?) -> String? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Choose"
        panel.message = "Choose the folder this agent will work in."
        if let path, !path.isEmpty {
            panel.directoryURL = URL(fileURLWithPath: path)
        }
        guard panel.runModal() == .OK else { return nil }
        return panel.url?.path
    }
}

struct WorktreeError: LocalizedError {
    var message: String
    var errorDescription: String? { message }
}

enum WorktreeCreator {
    static func storageRoot() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("AgentDock/worktrees", isDirectory: true)
    }

    static func isRepository(_ path: String) async -> Bool {
        guard !path.isEmpty else { return false }
        do {
            let output = try await run(executable: "/usr/bin/git", arguments: ["-C", path, "rev-parse", "--is-inside-work-tree"])
            return output.trimmingCharacters(in: .whitespacesAndNewlines) == "true"
        } catch {
            return false
        }
    }

    static func add(_ plan: WorktreePlan) async throws {
        _ = try await run(executable: "/usr/bin/git", arguments: plan.gitArguments)
    }

    private static func run(executable: String, arguments: [String]) async throws -> String {
        try await Task.detached {
            try runSync(executable: executable, arguments: arguments)
        }.value
    }

    private static func runSync(executable: String, arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr
        try process.run()

        let group = DispatchGroup()
        let lock = NSLock()
        var outData = Data()
        var errData = Data()
        group.enter()
        DispatchQueue.global().async {
            let data = stdout.fileHandleForReading.readDataToEndOfFile()
            lock.lock()
            outData = data
            lock.unlock()
            group.leave()
        }
        group.enter()
        DispatchQueue.global().async {
            let data = stderr.fileHandleForReading.readDataToEndOfFile()
            lock.lock()
            errData = data
            lock.unlock()
            group.leave()
        }
        group.wait()
        process.waitUntilExit()

        lock.lock()
        let output = String(data: outData, encoding: .utf8) ?? ""
        let errorText = String(data: errData, encoding: .utf8) ?? ""
        let status = process.terminationStatus
        lock.unlock()

        guard status == 0 else {
            let message = errorText.trimmingCharacters(in: .whitespacesAndNewlines)
            throw WorktreeError(message: message.isEmpty ? "git failed (\(status))." : message)
        }
        return output
    }
}

enum AppLaunch {
    private static var didFinish = false

    @MainActor
    static func finishIfNeeded(store: SessionStore) {
        guard !didFinish else { return }
        didFinish = true
        let center = UNUserNotificationCenter.current()
        center.delegate = AppRuntime.shared.notifications
        WaitingNotifier.registerCategories()
        WaitingNotifier.requestPermission()
        store.refreshDockBadge()
    }
}

enum WaitingNotifier {
    static let category = "agentdock.waiting"
    static let approve = "approve"
    static let deny = "deny"
    static let openAction = "open"

    static func registerCategories() {
        let actions = [
            UNNotificationAction(identifier: approve, title: "Approve", options: []),
            UNNotificationAction(identifier: deny, title: "Deny", options: []),
            UNNotificationAction(identifier: openAction, title: "Open", options: [.foreground]),
        ]
        let category = UNNotificationCategory(
            identifier: Self.category,
            actions: actions,
            intentIdentifiers: [],
            options: []
        )
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    static func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    @MainActor
    static func post(session: LiveSession) {
        let content = UNMutableNotificationContent()
        content.title = "\(session.name) needs approval"
        if let command = session.reading.command {
            content.body = "\(session.agentName) wants to run \(command)"
        } else if let question = session.reading.question {
            content.body = "\(session.agentName): \(question)"
        } else {
            content.body = "\(session.agentName) is waiting for input."
        }
        content.categoryIdentifier = category
        content.userInfo = ["sessionID": session.id.uuidString]
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: "waiting-\(session.id.uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }
}

final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let action = response.actionIdentifier
        let sessionID = response.notification.request.content.userInfo["sessionID"] as? String
        Task { @MainActor in
            AppRuntime.shared.handleNotification(action: action, sessionID: sessionID)
            completionHandler()
        }
    }
}
