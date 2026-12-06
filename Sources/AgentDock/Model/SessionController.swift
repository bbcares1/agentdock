import AppKit
import Observation
import AgentDockCore
import SwiftTerm

/// One running (or finished) agent session: its terminal view, process and status.
///
/// The terminal view is created once and kept for the life of the session, so SwiftUI
/// re-renders and tab switches never recreate the process.
@MainActor
@Observable
final class SessionController: Identifiable {
    let id: UUID
    var name: String
    let agent: AgentKind
    let folder: URL
    let createdAt: Date

    private(set) var status: SessionStatus = .working
    private(set) var statusChangedAt: Date
    private(set) var waitingReason: String?
    private(set) var exitStatus: ExitStatus?
    private(set) var hasStarted = false

    /// Called whenever `status` changes: (session, old, new). Set by `AppModel`.
    @ObservationIgnored var onStatusChange: ((SessionController, SessionStatus, SessionStatus) -> Void)?
    /// Called for the moments worth telling the user about (see `AttentionEvent`). Set by `AppModel`.
    @ObservationIgnored var onAttentionEvent: ((SessionController, AttentionEvent) -> Void)?
    /// `detector.completedTaskCount` as of the last sync, to spot a newly finished task.
    @ObservationIgnored private var seenCompletedTasks = 0
    /// When the session last stopped waiting. Back to waiting within `repeatWaitingWindow`
    /// counts as the same question (e.g. the CLI repainted after a focus change or a click),
    /// so the user is not notified twice.
    @ObservationIgnored private var lastLeftWaitingAt: Date?
    static let repeatWaitingWindow: TimeInterval = 3

    /// True once the agent's process has exited.
    var hasExited: Bool { exitStatus != nil }

    private let detector: StatusDetector
    @ObservationIgnored private var _terminalView: AgentTerminalView?
    private let isPreview: Bool

    /// Project label used for sidebar grouping: the folder's name.
    var project: String { folder.lastPathComponent }

    /// Folder path with the home directory abbreviated to `~`.
    var displayPath: String { (folder.path as NSString).abbreviatingWithTildeInPath }

    init(
        name: String,
        agent: AgentKind,
        folder: URL,
        detectorConfiguration: StatusDetectorConfiguration = .default
    ) {
        let now = Date()
        self.id = UUID()
        self.name = name
        self.agent = agent
        self.folder = folder
        self.createdAt = now
        self.statusChangedAt = now
        self.detector = StatusDetector(configuration: detectorConfiguration, clock: SystemTimeSource())
        self.isPreview = false
    }

    /// Preview-only initializer: a session frozen in a given state, with no process.
    init(previewName: String, agent: AgentKind, folder: URL, status: SessionStatus, since: TimeInterval, waitingReason: String? = nil, exitStatus: ExitStatus? = nil) {
        let now = Date()
        self.id = UUID()
        self.name = previewName
        self.agent = agent
        self.folder = folder
        self.createdAt = now.addingTimeInterval(-since)
        self.status = status
        self.statusChangedAt = now.addingTimeInterval(-since)
        self.waitingReason = waitingReason
        self.exitStatus = exitStatus
        self.detector = StatusDetector()
        self.isPreview = true
    }

    // MARK: Terminal

    /// The session's terminal view (created lazily, then reused forever).
    var terminalView: AgentTerminalView {
        if let view = _terminalView {
            return view
        }
        let view = AgentTerminalView(frame: NSRect(x: 0, y: 0, width: 800, height: 500))
        view.font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        view.nativeBackgroundColor = NSColor(srgbRed: 0.08, green: 0.08, blue: 0.09, alpha: 1)
        view.nativeForegroundColor = NSColor(srgbRed: 0.92, green: 0.92, blue: 0.92, alpha: 1)
        view.optionAsMetaKey = true
        view.onOutput = { [weak self] bytes in
            self?.handleOutput(bytes)
        }
        view.onExit = { [weak self] rawStatus in
            self?.handleExit(rawStatus)
        }
        view.onResize = { [weak self] in
            self?.detector.terminalResized()
        }
        view.onUserInput = { [weak self] in
            self?.detector.userTyped()
        }
        _terminalView = view
        return view
    }

    /// Launches the agent in the user's login shell, in the session folder.
    func start(shellPath: String) {
        guard !hasStarted, !isPreview else { return }
        hasStarted = true

        let script = ShellCommand.launchScript(directory: folder.path, command: agent.commandWords)
        var environment = Terminal.getEnvironmentVariables(termName: "xterm-256color", trueColor: true)
        environment.append("SHELL=\(shellPath)")
        environment.append("TERM_PROGRAM=AgentDock")
        // A minimal PATH so the login shell can start; its profile files extend it.
        environment.append("PATH=/usr/bin:/bin:/usr/sbin:/sbin")

        terminalView.startProcess(
            executable: shellPath,
            args: ShellCommand.loginShellArguments(script: script),
            environment: environment,
            execName: nil
        )
    }

    /// Sends raw text to the agent as if typed. Used by the quick-reply chips; only ever
    /// called in response to a user click.
    func send(_ text: String) {
        guard hasStarted, !hasExited else { return }
        terminalView.send(txt: text)
    }

    /// Terminates the process (SIGTERM via SwiftTerm). Safe to call more than once.
    func terminate() {
        guard hasStarted, exitStatus == nil else { return }
        _terminalView?.terminate()
    }

    // MARK: Status

    /// Called by `AppModel`'s timer. Uses a snapshot of the visible screen, which is more
    /// reliable than the raw stream for full-screen TUIs.
    func evaluateStatus() {
        guard hasStarted, exitStatus == nil else { return }
        // Reading the screen is cheap, but skip it while output is streaming: the detector
        // returns `.working` without looking at lines in that case anyway.
        let lines: [String]?
        if detector.quietDuration >= detector.configuration.waitingQuietThreshold {
            lines = _terminalView?.visibleLines()
        } else {
            lines = nil
        }
        detector.evaluate(screenLines: lines)
        syncFromDetector()
    }

    private func handleOutput(_ bytes: ArraySlice<UInt8>) {
        let countedAsActivity = detector.ingest(bytes)
        // Flip to "working" immediately when output resumes (e.g. after the user answered),
        // instead of waiting for the next timer tick. A repaint after a resize or the echo of
        // the user's own typing is not activity and must not flip it.
        if countedAsActivity, status != .working {
            detector.evaluate()
            syncFromDetector()
        }
    }

    private func handleExit(_ rawStatus: Int32?) {
        detector.processExited(rawWaitStatus: rawStatus)
        syncFromDetector()
    }

    private func syncFromDetector() {
        let old = status
        let new = detector.status
        let justExited = exitStatus == nil && detector.exitStatus != nil
        if waitingReason != detector.waitingReason {
            waitingReason = detector.waitingReason
        }
        if exitStatus != detector.exitStatus {
            exitStatus = detector.exitStatus
        }
        if old != new {
            status = new
            statusChangedAt = detector.statusChangedAt
            onStatusChange?(self, old, new)
        } else if justExited {
            // e.g. a session already "done" with its task, then /exit: same status, new meaning.
            statusChangedAt = detector.statusChangedAt
        }

        if justExited, let exit = exitStatus {
            onAttentionEvent?(self, .exited(exit))
        } else if old != new, new == .waiting, !isRepeatOfRecentWaiting {
            onAttentionEvent?(self, .waiting)
        } else if old != new, new == .done, detector.completedTaskCount > seenCompletedTasks {
            onAttentionEvent?(self, .taskDone(duration: detector.lastTaskDuration ?? 0))
        }
        seenCompletedTasks = detector.completedTaskCount
        if old == .waiting, new != .waiting {
            lastLeftWaitingAt = statusChangedAt
        }
    }

    private var isRepeatOfRecentWaiting: Bool {
        guard let left = lastLeftWaitingAt else { return false }
        return statusChangedAt.timeIntervalSince(left) < Self.repeatWaitingWindow
    }

    /// "Claude Code · Waiting 1 m", "Gemini CLI · Done", "Claude Code · Exit code 1".
    func subtitle(now: Date = Date()) -> String {
        let elapsed = DurationFormatting.compact(now.timeIntervalSince(statusChangedAt))
        switch status {
        case .working, .waiting, .idle:
            return "\(agent.displayName) · \(status.displayName) \(elapsed)"
        case .done:
            return hasExited
                ? "\(agent.displayName) · Exited \(elapsed) ago"
                : "\(agent.displayName) · Done \(elapsed) ago"
        case .error:
            let detail = exitStatus?.shortDescription.capitalizedFirst ?? "Error"
            return "\(agent.displayName) · \(detail)"
        }
    }
}

/// Something a session did that the user may want a notification about.
enum AttentionEvent {
    /// A question or approval dialog is waiting for the user.
    case waiting
    /// The agent finished a task and is back at its prompt.
    case taskDone(duration: TimeInterval)
    /// The process exited (status 0 -> done, anything else -> error).
    case exited(ExitStatus)
}

extension String {
    var capitalizedFirst: String {
        guard let first else { return self }
        return first.uppercased() + dropFirst()
    }
}
