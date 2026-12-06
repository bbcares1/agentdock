import AppKit
import Observation
import AgentDockCore

/// App-wide state: the list of sessions, the selection, agent availability, and the
/// periodic status evaluation that drives dots, the Dock badge and notifications.
@MainActor
@Observable
final class AppModel {
    /// Shared instance used by the app scenes and the app delegate.
    static let shared = AppModel()

    private(set) var sessions: [SessionController] = []
    var selectedSessionID: UUID?
    var isShowingNewSession = false
    private(set) var agentAvailability: [String: AgentAvailability] = [:]
    private(set) var notificationsPausedUntil: Date?

    let notifications: NotificationService?
    /// Notification (and any future) permission status, shared by onboarding and Settings.
    let permissions: PermissionCenter
    /// Welcome -> permission check -> main UI.
    let onboarding: OnboardingFlow
    @ObservationIgnored private var tickTask: Task<Void, Never>?
    @ObservationIgnored private var availabilityTask: Task<Void, Never>?
    let shellPath: String
    /// Opens the main window via SwiftUI's `openWindow`; registered by a scene view.
    @ObservationIgnored var openMainWindow: (() -> Void)?
    /// The main window, registered by `RootView` (via `WindowReader`) once it is on screen.
    @ObservationIgnored weak var mainWindow: NSWindow?
    private let isLive: Bool

    /// - Parameter live: false for SwiftUI previews (no timer, no notifications, no Dock badge).
    init(live: Bool = true) {
        self.shellPath = AgentLocator.loginShellPath()
        self.isLive = live
        self.notifications = live ? NotificationService() : nil
        let permissions = PermissionCenter(live: live)
        self.permissions = permissions
        self.onboarding = OnboardingFlow(live: live, permissions: permissions)
        notifications?.onAction = { [weak self] id, action in
            self?.handleNotificationAction(id, action)
        }
        if live {
            startTicking()
        }
    }

    // MARK: Derived state

    var selectedSession: SessionController? {
        guard let selectedSessionID else { return nil }
        return sessions.first { $0.id == selectedSessionID }
    }

    var summary: StatusSummary {
        StatusSummary(sessions.map(\.status))
    }

    /// Sessions grouped by project folder, in first-created order.
    var sessionsByProject: [ProjectGroup] {
        var order: [String] = []
        var groups: [String: [SessionController]] = [:]
        for session in sessions {
            let key = session.folder.standardizedFileURL.path
            if groups[key] == nil {
                order.append(key)
            }
            groups[key, default: []].append(session)
        }
        return order.map { key in
            let members = groups[key] ?? []
            return ProjectGroup(id: key, project: members.first?.project ?? key, sessions: members)
        }
    }

    /// True once onboarding is over and the sessions UI is showing. Session commands and
    /// keyboard shortcuts do nothing before that.
    var isMainUIActive: Bool {
        onboarding.isInMainUI
    }

    /// Sessions in quick-navigation order (= tab order), with their ⌘1–⌘9 shortcuts.
    var quickNavEntries: [QuickNavEntry<SessionController>] {
        QuickNavShortcuts.entries(for: sessions)
    }

    var waitingSessions: [SessionController] {
        sessions.filter { $0.status == .waiting }
    }

    var areNotificationsPaused: Bool {
        guard let until = notificationsPausedUntil else { return false }
        return until > Date()
    }

    // MARK: Sessions

    @discardableResult
    func createSession(name: String, agent: AgentKind, folder: URL) -> SessionController {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let session = SessionController(
            name: trimmed.isEmpty ? folder.lastPathComponent : trimmed,
            agent: agent,
            folder: folder,
            detectorConfiguration: Self.detectorConfiguration()
        )
        session.onStatusChange = { [weak self] session, old, new in
            self?.sessionStatusChanged(session, from: old, to: new)
        }
        session.onAttentionEvent = { [weak self] session, event in
            self?.notify(session, event)
        }
        sessions.append(session)
        selectedSessionID = session.id
        session.start(shellPath: shellPath)
        updateDockBadge()
        return session
    }

    /// Terminates the process (if still running) and removes the session.
    func closeSession(_ id: UUID) {
        guard let index = sessions.firstIndex(where: { $0.id == id }) else { return }
        let session = sessions[index]
        session.onStatusChange = nil
        session.onAttentionEvent = nil
        session.terminate()
        notifications?.removeNotifications(for: id)
        sessions.remove(at: index)
        if selectedSessionID == id {
            let neighbor = sessions.indices.contains(index) ? sessions[index] : sessions.last
            selectedSessionID = neighbor?.id
        }
        updateDockBadge()
    }

    func terminateAll() {
        for session in sessions {
            session.terminate()
        }
    }

    /// Selects a session and brings the main window forward.
    func jump(to id: UUID) {
        guard sessions.contains(where: { $0.id == id }) else { return }
        selectedSessionID = id
        notifications?.removeNotifications(for: id)
        bringMainWindowForward()
    }

    /// ⌘1–⌘9: the Nth row of the quick-navigation list (the Nth tab). Focuses it in the main
    /// window. Returns false when there is no session at that position.
    @discardableResult
    func selectSession(atShortcutDigit digit: Int) -> Bool {
        guard isMainUIActive,
              let index = QuickNavShortcuts.index(forDigit: digit, itemCount: sessions.count)
        else { return false }
        jump(to: sessions[index].id)
        return true
    }

    /// ⌥⌘J and the toolbar "waiting" pill: cycles through sessions that are waiting for the user.
    /// Beeps when there is nowhere to go, instead of silently doing nothing.
    func jumpToNextWaiting() {
        let waiting = waitingSessions
        guard isMainUIActive, !waiting.isEmpty else {
            NSSound.beep()
            return
        }
        if let current = selectedSessionID, let position = waiting.firstIndex(where: { $0.id == current }) {
            jump(to: waiting[(position + 1) % waiting.count].id)
        } else {
            jump(to: waiting[0].id)
        }
    }

    func pauseNotifications(for interval: TimeInterval = 3_600) {
        notificationsPausedUntil = Date().addingTimeInterval(interval)
    }

    func resumeNotifications() {
        notificationsPausedUntil = nil
    }

    #if DEBUG
    /// Preview support only (see `PreviewData`). Never called by the running app.
    func loadPreviewSessions(_ previewSessions: [SessionController]) {
        sessions = previewSessions
        selectedSessionID = previewSessions.first?.id
        for agent in AgentKind.builtIn {
            agentAvailability[agent.id] = agent.id == AgentKind.geminiCLI.id ? .notFound : .available(path: "/usr/local/bin/\(agent.executable)")
        }
    }
    #endif

    // MARK: Agent availability

    func refreshAgentAvailability() {
        guard isLive, availabilityTask == nil else { return }
        for agent in AgentKind.builtIn where agentAvailability[agent.id] == nil {
            agentAvailability[agent.id] = .checking
        }
        let shell = shellPath
        availabilityTask = Task { [weak self] in
            let results = await AgentLocator.resolveAll(AgentKind.builtIn, shellPath: shell)
            guard let self else { return }
            self.agentAvailability = results
            self.availabilityTask = nil
        }
    }

    func availability(of agent: AgentKind) -> AgentAvailability {
        agentAvailability[agent.id] ?? .checking
    }

    // MARK: Status handling

    private func startTicking() {
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 500_000_000)
                guard let self else { return }
                self.tick()
            }
        }
    }

    private func tick() {
        for session in sessions {
            session.evaluateStatus()
        }
        if let until = notificationsPausedUntil, until <= Date() {
            notificationsPausedUntil = nil
        }
    }

    private func sessionStatusChanged(_ session: SessionController, from old: SessionStatus, to new: SessionStatus) {
        updateDockBadge()
        if old == .waiting {
            // The question was probably answered, so its banner is stale. Wait a moment first:
            // a CLI repainting after a focus change briefly leaves "waiting" and comes back.
            Task { @MainActor [weak self, weak session] in
                try? await Task.sleep(nanoseconds: UInt64(SessionController.repeatWaitingWindow * 1_000_000_000))
                guard let self, let session, session.status != .waiting else { return }
                self.notifications?.removeWaitingNotification(for: session.id)
            }
        }
    }

    /// True when AgentDock is the active app and its main window is on screen. Notifications
    /// are only for when the user is somewhere else.
    private var isMainWindowInFront: Bool {
        guard NSApp.isActive, let window = Self.existingMainWindow() else { return false }
        return window.isVisible && !window.isMiniaturized
    }

    /// Posts a notification for waiting / done / error, unless the user is in AgentDock or
    /// notifications are paused. Working and idle never notify.
    ///
    /// Title: the project. Body: agent + state, e.g. "Claude Code is waiting for your reply".
    private func notify(_ session: SessionController, _ event: AttentionEvent) {
        let inFront = isMainWindowInFront
        NotificationService.log.info("\(String(describing: event), privacy: .public) for \(session.project, privacy: .public); paused: \(self.areNotificationsPaused, privacy: .public), main window in front: \(inFront, privacy: .public)")
        guard !areNotificationsPaused, !inFront, let notifications else { return }

        let agent = session.agent.displayName
        switch event {
        case .waiting:
            notifications.postWaiting(sessionID: session.id, title: session.project, body: "\(agent) is waiting for your reply")
        case .taskDone:
            notifications.postFinished(sessionID: session.id, title: session.project, body: "\(agent) is done")
        case .exited(let exit):
            let body = exit.isSuccess
                ? "\(agent) is done and has exited"
                : "\(agent) stopped with an error (\(exit.shortDescription))"
            notifications.postFinished(sessionID: session.id, title: session.project, body: body)
        }
    }

    private func handleNotificationAction(_ id: UUID, _ action: NotificationService.Action) {
        guard let session = sessions.first(where: { $0.id == id }) else { return }
        switch action {
        case .approve:
            // Explicit user click on the notification's Approve button.
            session.send(QuickReply.approve.keys)
        case .deny:
            session.send(QuickReply.deny.keys)
        case .open:
            jump(to: id)
        }
    }

    private func updateDockBadge() {
        guard isLive else { return }
        NSApp.dockTile.badgeLabel = summary.dockBadgeLabel
    }

    // MARK: Helpers

    /// Activates the app and shows the main window, reopening it if it was closed.
    func bringMainWindowForward() {
        NSApp.activate(ignoringOtherApps: true)
        if let window = Self.existingMainWindow() {
            if window.isMiniaturized {
                window.deminiaturize(nil)
            }
            window.makeKeyAndOrderFront(nil)
        } else {
            openMainWindow?()
        }
    }

    /// True for the window that hosts the main UI (not its sheets, Settings or panels).
    func isMainWindow(_ window: NSWindow?) -> Bool {
        guard let window, !(window is NSPanel) else { return false }
        if let mainWindow {
            return window === mainWindow
        }
        return window.identifier?.rawValue.hasPrefix(MainWindowID.value) ?? false
    }

    /// SwiftUI gives `Window(id: "main")` an identifier that starts with the scene id.
    private static func existingMainWindow() -> NSWindow? {
        NSApp.windows.first { window in
            !(window is NSPanel) && window.canBecomeMain
                && (window.identifier?.rawValue.hasPrefix(MainWindowID.value) ?? false)
        } ?? NSApp.windows.first { !($0 is NSPanel) && $0.canBecomeMain && $0.isVisible }
    }

    /// Detector settings, tunable with `defaults write <bundle id or AgentDock> <key> <value>`.
    static func detectorConfiguration(defaults: UserDefaults = .standard) -> StatusDetectorConfiguration {
        var configuration = StatusDetectorConfiguration()
        let waiting = defaults.double(forKey: SettingsKey.waitingQuietSeconds)
        let idle = defaults.double(forKey: SettingsKey.idleQuietSeconds)
        configuration = StatusDetectorConfiguration(
            waitingQuietThreshold: waiting > 0 ? waiting : configuration.waitingQuietThreshold,
            idleQuietThreshold: idle > 0 ? idle : configuration.idleQuietThreshold
        )
        if let extra = defaults.stringArray(forKey: SettingsKey.extraWaitingPatterns) {
            let rules = extra.enumerated().compactMap { index, pattern in
                PromptRule(name: "user-\(index)", pattern: pattern, lineWindow: 6, caseInsensitive: true)
            }
            configuration.waitingRules += rules
        }
        return configuration
    }
}

/// A sidebar section: sessions that share a project folder name.
struct ProjectGroup: Identifiable {
    /// Standardized folder path.
    let id: String
    /// Display name: the folder's last path component.
    let project: String
    let sessions: [SessionController]
}

enum SettingsKey {
    static let waitingQuietSeconds = "waitingQuietSeconds"
    static let idleQuietSeconds = "idleQuietSeconds"
    static let extraWaitingPatterns = "extraWaitingPatterns"
}

enum MainWindowID {
    static let value = "main"
}

/// Quick replies offered while a session waits. They only send keystrokes, and only when clicked.
enum QuickReply: CaseIterable, Identifiable {
    case approve
    case deny

    var id: Self { self }

    var title: String {
        switch self {
        case .approve: return "Approve"
        case .deny: return "Deny"
        }
    }

    var keyHint: String {
        switch self {
        case .approve: return "⏎"
        case .deny: return "⎋"
        }
    }

    var helpText: String {
        switch self {
        case .approve: return "Send Return to the agent (accepts the highlighted option)"
        case .deny: return "Send Escape to the agent (cancels / denies)"
        }
    }

    /// Keystrokes sent to the terminal: Return accepts the highlighted option, Escape cancels.
    var keys: String {
        switch self {
        case .approve: return "\r"
        case .deny: return "\u{1B}"
        }
    }
}
