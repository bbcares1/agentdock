import AgentDockCore
import Foundation
import Observation

struct SessionGroup: Identifiable {
    var id: String
    var name: String
    var sessions: [LiveSession]
}

@MainActor
@Observable
final class LiveSession: Identifiable {
    var id: UUID
    var name: String
    var agentID: String
    var executablePath: String
    var folderPath: String
    var workingDirectory: String
    var usesWorktree: Bool
    var createdAt: Date
    var shouldRun: Bool
    var launchToken: UUID
    var status: SessionStatus
    var statusSince: Date
    var lastOutputAt: Date?
    var output: String
    var decoder: UTF8TailDecoder
    var process: ProcessLiveness
    var exitCode: Int32?
    var reading: PromptReading
    var replyDraft: String
    var launchError: String?

    init(record: SessionRecord, start: Bool, now: Date) {
        id = record.id
        name = record.name
        agentID = record.agentID
        executablePath = record.executablePath
        folderPath = record.folderPath
        workingDirectory = record.workingDirectory
        usesWorktree = record.usesWorktree
        createdAt = record.createdAt
        shouldRun = start
        launchToken = UUID()
        status = start ? .working : .done
        statusSince = now
        lastOutputAt = nil
        output = ""
        decoder = UTF8TailDecoder()
        process = start ? .running : .notStarted
        exitCode = nil
        reading = .empty
        replyDraft = ""
        launchError = nil
    }

    var agentName: String { AgentCatalog.displayName(id: agentID) }
    var projectName: String { ProjectName.from(folderPath: folderPath) }

    var record: SessionRecord {
        SessionRecord(
            id: id,
            name: name,
            agentID: agentID,
            executablePath: executablePath,
            folderPath: folderPath,
            workingDirectory: workingDirectory,
            usesWorktree: usesWorktree,
            createdAt: createdAt
        )
    }
}

@MainActor
@Observable
final class SessionStore {
    var sessions: [LiveSession] = []
    var selection: UUID?
    var isPresentingNewSession = false
    var notificationsPausedUntil: Date?
    var now: Date
    var renameTarget: UUID?
    var renameText = ""
    var pendingCloseID: UUID?

    let illustrative: Bool
    private let persistence: SessionPersistence
    private let detector = StatusDetector()
    /// Invalidated from `deinit`, which is nonisolated. The timer is only created on the main run loop.
    nonisolated(unsafe) private var timer: Timer?
    private let pauseKey = "notificationsPausedUntil"

    init(persistence: SessionPersistence = .live, seeded: [LiveSession]? = nil, now: Date = Date()) {
        self.persistence = persistence
        self.now = now
        self.illustrative = seeded != nil
        if let seeded {
            sessions = seeded
            selection = seeded.first?.id
        } else {
            restore()
        }
    }

    deinit {
        let timer = timer
        if Thread.isMainThread {
            timer?.invalidate()
        } else {
            DispatchQueue.main.async {
                timer?.invalidate()
            }
        }
    }

    var counts: StatusCounts {
        StatusCounts(sessions.map(\.status))
    }

    var menuBarStatus: SessionStatus {
        SessionStatus.mostUrgent(sessions.map(\.status))
    }

    var notificationsArePaused: Bool {
        guard let notificationsPausedUntil else { return false }
        return notificationsPausedUntil > now
    }

    var selectedSession: LiveSession? {
        sessions.first { $0.id == selection }
    }

    var groups: [SessionGroup] {
        var order: [String] = []
        var buckets: [String: [LiveSession]] = [:]
        for session in sessions {
            if buckets[session.folderPath] == nil {
                order.append(session.folderPath)
            }
            buckets[session.folderPath, default: []].append(session)
        }
        return order.map { path in
            SessionGroup(id: path, name: ProjectName.from(folderPath: path), sessions: buckets[path] ?? [])
        }
    }

    func shortcutNumber(for id: UUID) -> Int? {
        guard let index = sessions.firstIndex(where: { $0.id == id }), index < 9 else { return nil }
        return index + 1
    }

    func add(record: SessionRecord) {
        let session = LiveSession(record: record, start: true, now: Date())
        sessions.append(session)
        selection = session.id
        now = Date()
        save()
        updateChrome()
    }

    func requestClose(id: UUID) {
        guard let session = session(id: id) else { return }
        if session.process == .running {
            pendingCloseID = id
        } else {
            close(id: id)
        }
    }

    func close(id: UUID) {
        pendingCloseID = nil
        TerminalCache.shared.remove(id)
        sessions.removeAll { $0.id == id }
        if selection == id {
            selection = sessions.first?.id
        }
        save()
        updateChrome()
    }

    func restart(id: UUID) {
        guard let session = session(id: id) else { return }
        guard FileManager.default.isExecutableFile(atPath: session.executablePath) else {
            session.launchError = "\(session.agentName) is not on disk at \(session.executablePath)."
            session.process = .exited(code: nil)
            session.exitCode = nil
            session.status = .error
            session.statusSince = Date()
            now = Date()
            updateChrome()
            return
        }
        session.launchError = nil
        session.output = ""
        session.decoder = UTF8TailDecoder()
        session.lastOutputAt = nil
        session.exitCode = nil
        session.reading = .empty
        session.replyDraft = ""
        session.process = .running
        session.status = .working
        session.statusSince = Date()
        session.shouldRun = true
        session.launchToken = UUID()
        now = Date()
        updateChrome()
    }

    func beginRename(id: UUID) {
        guard let session = session(id: id) else { return }
        renameText = session.name
        renameTarget = id
    }

    func commitRename() {
        defer { renameTarget = nil }
        let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let id = renameTarget, !trimmed.isEmpty, let session = session(id: id) else { return }
        session.name = trimmed
        save()
    }

    func jump(to id: UUID) {
        selection = id
        guard !illustrative else { return }
        WindowActivator.focusMain()
    }

    func jumpToWaiting() {
        guard let id = sessions.first(where: { $0.status == .waiting })?.id else { return }
        jump(to: id)
    }

    func pauseNotificationsForOneHour() {
        let until = Date().addingTimeInterval(60 * 60)
        notificationsPausedUntil = until
        now = Date()
        UserDefaults.standard.set(until, forKey: pauseKey)
    }

    func resumeNotifications() {
        notificationsPausedUntil = nil
        UserDefaults.standard.removeObject(forKey: pauseKey)
    }

    func send(_ text: String, to id: UUID) {
        TerminalRegistry.shared.send(text, to: id)
        guard let session = session(id: id) else { return }
        now = Date()
        session.lastOutputAt = now
        if session.status == .waiting {
            session.status = .working
            session.statusSince = now
            session.reading = .empty
        }
        updateChrome()
    }

    func sendKey(_ key: TerminalKey, to id: UUID) {
        send(key.rawValue, to: id)
    }

    func sendReply(sessionID: UUID) {
        guard let session = session(id: sessionID) else { return }
        let text = session.replyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        session.replyDraft = ""
        send(text + "\r", to: sessionID)
    }

    func prefillReply(sessionID: UUID, text: String) {
        session(id: sessionID)?.replyDraft = text
    }

    func launch(for session: LiveSession) -> ProcessLaunch {
        let parent = ProcessInfo.processInfo.environment
        let home = parent["HOME"] ?? NSHomeDirectory()
        return ProcessLaunch(
            executable: session.executablePath,
            arguments: [],
            environment: LaunchEnvironment.variables(parent: parent, home: home),
            workingDirectory: session.workingDirectory
        )
    }

    func noteOutput(sessionID: UUID, bytes: [UInt8]) {
        guard let session = session(id: sessionID) else { return }
        let text = session.decoder.append(bytes)
        if !text.isEmpty {
            session.output.append(text)
            trim(session)
        }
        if TerminalText.containsVisibleContent(text) {
            now = Date()
            session.lastOutputAt = now
        }
        apply(detector.evaluate(observation(for: session)), to: session)
    }

    func noteExit(sessionID: UUID, code: Int32?) {
        guard let session = session(id: sessionID) else { return }
        now = Date()
        session.process = .exited(code: code)
        session.exitCode = code
        apply(detector.evaluate(observation(for: session)), to: session)
        save()
    }

    private func restore() {
        sessions = persistence.load().map { LiveSession(record: $0, start: false, now: Date()) }
        selection = sessions.first?.id
        if let stored = UserDefaults.standard.object(forKey: pauseKey) as? Date, stored > Date() {
            notificationsPausedUntil = stored
        }
        startClock()
    }

    func refreshDockBadge() {
        updateChrome()
    }

    private func startClock() {
        timer?.invalidate()
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshClock()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func refreshClock() {
        now = Date()
        for session in sessions where session.process == .running {
            apply(detector.evaluate(observation(for: session)), to: session)
        }
    }

    private func apply(_ verdict: StatusVerdict, to session: LiveSession) {
        let previous = session.status
        session.reading = verdict.reading
        if let code = verdict.exitCode {
            session.exitCode = code
        }
        guard verdict.status != previous else { return }
        session.status = verdict.status
        session.statusSince = now
        if NotificationGate.shouldNotify(
            previous: previous,
            next: verdict.status,
            pausedUntil: notificationsPausedUntil,
            now: now
        ), !illustrative {
            WaitingNotifier.post(session: session)
        }
        updateChrome()
    }

    private func observation(for session: LiveSession) -> StatusObservation {
        StatusObservation(
            output: session.output,
            lastOutputAt: session.lastOutputAt,
            now: now,
            process: session.process
        )
    }

    private func trim(_ session: LiveSession) {
        let limit = 80_000
        guard session.output.count > limit else { return }
        let drop = session.output.count - 60_000
        let start = session.output.index(session.output.startIndex, offsetBy: drop)
        if let newline = session.output[start...].firstIndex(of: "\n") {
            session.output = String(session.output[session.output.index(after: newline)...])
        } else {
            session.output = String(session.output[start...])
        }
    }

    private func session(id: UUID) -> LiveSession? {
        sessions.first { $0.id == id }
    }

    private func save() {
        persistence.save(sessions.map(\.record))
    }

    private func updateChrome() {
        guard !illustrative else { return }
        DockBadge.update(waitingCount: counts.waiting)
    }
}

struct SessionPersistence: Sendable {
    var fileURL: URL?

    static let memory = SessionPersistence(fileURL: nil)

    static var live: SessionPersistence {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return SessionPersistence(fileURL: base.appendingPathComponent("AgentDock/sessions.json"))
    }

    func load() -> [SessionRecord] {
        guard let fileURL, let data = try? Data(contentsOf: fileURL) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([SessionRecord].self, from: data)) ?? []
    }

    func save(_ records: [SessionRecord]) {
        guard let fileURL else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(records) else { return }
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: fileURL, options: .atomic)
    }
}
