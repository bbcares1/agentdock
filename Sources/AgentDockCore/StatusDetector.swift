import Foundation

/// Tunables for `StatusDetector`.
public struct StatusDetectorConfiguration {
    /// How long output must be quiet before ordinary prompt heuristics apply.
    public var waitingQuietThreshold: TimeInterval
    /// Output quiet for this long *without* any recognised prompt also counts as "idle".
    public var idleQuietThreshold: TimeInterval
    /// How many characters of stripped output to keep for the stream-based fallback.
    public var tailCapacity: Int
    /// Questions / approval dialogs: the agent is waiting for the user's answer.
    public var waitingRules: [PromptRule]
    /// The agent's empty input box is open: ready for a new instruction (idle). Beats `waitingRules`.
    public var inputBoxRules: [PromptRule]
    /// Bare prompt characters: ready for a new command (idle). Loses to `waitingRules`.
    public var inputPromptRules: [PromptRule]
    /// Rules that veto "waiting" because the agent says it is still busy.
    public var busyRules: [PromptRule]
    /// After the terminal is resized, output for this long is treated as a screen redraw
    /// (TUIs repaint on SIGWINCH) rather than as the agent doing work.
    public var resizeRedrawGrace: TimeInterval
    /// After the user presses a key, output for this long is treated as the terminal echoing
    /// the keystroke (or redrawing its input box) rather than as the agent doing work.
    public var inputEchoGrace: TimeInterval
    /// A stretch of work (leaving the prompt until back at it) must last at least this long to
    /// count as a finished task (`.done`). Shorter blips return to the previous ready status.
    public var minimumTaskDuration: TimeInterval

    public init(
        waitingQuietThreshold: TimeInterval = 1.5,
        idleQuietThreshold: TimeInterval = 30,
        tailCapacity: Int = 8_192,
        waitingRules: [PromptRule] = PromptRule.defaultWaitingRules,
        inputBoxRules: [PromptRule] = PromptRule.defaultInputBoxRules,
        inputPromptRules: [PromptRule] = PromptRule.defaultInputPromptRules,
        busyRules: [PromptRule] = PromptRule.defaultBusyRules,
        resizeRedrawGrace: TimeInterval = 1.0,
        inputEchoGrace: TimeInterval = 0.5,
        minimumTaskDuration: TimeInterval = 3
    ) {
        self.waitingQuietThreshold = waitingQuietThreshold
        self.idleQuietThreshold = max(idleQuietThreshold, waitingQuietThreshold)
        self.tailCapacity = max(256, tailCapacity)
        self.waitingRules = waitingRules
        self.inputBoxRules = inputBoxRules
        self.inputPromptRules = inputPromptRules
        self.busyRules = busyRules
        self.resizeRedrawGrace = max(0, resizeRedrawGrace)
        self.inputEchoGrace = max(0, inputEchoGrace)
        self.minimumTaskDuration = max(0, minimumTaskDuration)
    }

    public static let `default` = StatusDetectorConfiguration()
}

/// Infers what a terminal agent is doing from its output and timing alone.
///
/// Feed it every chunk of PTY output with `ingest(_:)`, call `evaluate(screenLines:)`
/// periodically (e.g. twice a second), and call `processExited(rawWaitStatus:)` when
/// the child exits. Pure Foundation; time comes from an injectable `TimeSource`.
///
/// Rules, in order:
/// 1. Process exited -> `.done` (status 0) or `.error` (anything else). Final.
/// 2. A visible answer dialog with input controls -> `.waiting`, even while it redraws.
/// 3. Output within the last `waitingQuietThreshold` seconds -> `.working`.
///    (Repaints right after a resize and echoes of the user's own keystrokes don't count.)
/// 4. A busy rule matches the bottom lines (e.g. "esc to interrupt") -> `.working`.
/// 5. An input-box rule matches (e.g. "? for shortcuts") -> ready.
/// 6. A waiting rule matches (a question, an approval dialog) -> `.waiting`.
/// 7. An input-prompt rule matches (e.g. "❯ ", "% ") -> ready.
/// 8. Quiet for at least `idleQuietThreshold` -> ready.
/// 9. Otherwise -> `.working` (a short pause in output).
///
/// "Ready" (back at the prompt) is `.idle` until the agent has finished a task, and `.done`
/// after that: a task is a stretch of work, from leaving the prompt until returning to it,
/// lasting at least `minimumTaskDuration`.
public final class StatusDetector {
    public let configuration: StatusDetectorConfiguration
    private let clock: TimeSource

    public private(set) var status: SessionStatus = .working
    /// When `status` last changed.
    public private(set) var statusChangedAt: Date
    /// When output (any bytes) was last received.
    public private(set) var lastOutputAt: Date
    /// The line that triggered `.waiting`, e.g. "Do you want to proceed?". Nil in other states.
    public private(set) var waitingReason: String?
    /// Set once the process has exited.
    public private(set) var exitStatus: ExitStatus?
    /// Total bytes received; useful for debugging.
    public private(set) var bytesReceived: Int = 0

    private var stripper = ANSIStripper()
    private var tail = ""
    private var pendingUTF8: [UInt8] = []
    /// Output before this time is a resize repaint or a keystroke echo, not activity.
    private var outputGraceUntil: Date?

    /// How many tasks have finished (each one moved the session to `.done`). Lets the host tell
    /// a newly finished task apart from a short blip that returned to an earlier `.done`.
    public private(set) var completedTaskCount = 0
    /// How long the most recently finished task took.
    public private(set) var lastTaskDuration: TimeInterval?
    /// Status shown while at the prompt: `.idle` until the first finished task, then `.done`.
    private var readyStatus: SessionStatus = .idle
    /// When the agent last left the prompt; nil while at the prompt and during startup.
    private var taskStartedAt: Date?

    public init(configuration: StatusDetectorConfiguration = .default, clock: TimeSource = SystemTimeSource()) {
        self.configuration = configuration
        self.clock = clock
        let now = clock.now()
        self.statusChangedAt = now
        self.lastOutputAt = now
    }

    // MARK: Input

    /// Record that the terminal was resized. The agent will most likely repaint its screen,
    /// and that repaint must not be mistaken for work: otherwise a layout change caused by
    /// the status itself (e.g. the waiting bar appearing) would flip the status back and forth.
    public func terminalResized() {
        extendOutputGrace(by: configuration.resizeRedrawGrace)
    }

    /// Record that the user typed into the terminal. The echo (or the agent redrawing its
    /// input box) must not count as the agent working.
    public func userTyped() {
        extendOutputGrace(by: configuration.inputEchoGrace)
    }

    /// True while output is treated as a repaint or echo rather than activity.
    public var isInOutputGrace: Bool {
        guard let until = outputGraceUntil else { return false }
        return clock.now() < until
    }

    private func extendOutputGrace(by interval: TimeInterval) {
        guard exitStatus == nil, interval > 0 else { return }
        let until = clock.now().addingTimeInterval(interval)
        if let current = outputGraceUntil, current > until { return }
        outputGraceUntil = until
    }

    /// Feed raw PTY bytes. Incomplete UTF-8 sequences at the end are held until the next chunk.
    /// Returns true if the output counted as activity (false for a resize repaint or keystroke echo).
    @discardableResult
    public func ingest<Bytes: Sequence>(_ bytes: Bytes) -> Bool where Bytes.Element == UInt8 {
        guard exitStatus == nil else { return false }
        let before = pendingUTF8.count
        pendingUTF8.append(contentsOf: bytes)
        let added = pendingUTF8.count - before
        guard added > 0 else { return false }
        bytesReceived += added

        let completeCount = UTF8Boundary.completePrefixLength(pendingUTF8)
        guard completeCount > 0 else { return false }
        let text = String(decoding: pendingUTF8[0..<completeCount], as: UTF8.self)
        pendingUTF8.removeFirst(completeCount)
        return consume(text)
    }

    /// Feed already-decoded output (tests, or hosts that decode themselves).
    @discardableResult
    public func ingest(text: String) -> Bool {
        guard exitStatus == nil, !text.isEmpty else { return false }
        bytesReceived += text.utf8.count
        return consume(text)
    }

    /// Strips escape sequences, keeps the text for the stream fallback, and records activity.
    ///
    /// Only output with visible characters counts as activity. Pure control sequences, such
    /// as a terminal-title spinner (Claude Code animates the title while a tool call waits for
    /// your answer), cursor show/hide or mode switches, change nothing on screen and must not
    /// keep a session that is asking you something in "working".
    private func consume(_ text: String) -> Bool {
        let stripped = stripper.strip(text)
        appendToTail(stripped)
        let hasVisibleText = stripped.unicodeScalars.contains { !CharacterSet.whitespacesAndNewlines.contains($0) }
        return hasVisibleText && noteOutput()
    }

    /// Record that the process exited. `rawWaitStatus` is the value filled in by `waitpid`.
    @discardableResult
    public func processExited(rawWaitStatus: Int32?) -> SessionStatus {
        processExited(ExitStatus(rawWaitStatus: rawWaitStatus))
    }

    @discardableResult
    public func processExited(_ exit: ExitStatus) -> SessionStatus {
        exitStatus = exit
        waitingReason = nil
        taskStartedAt = nil
        setStatus(exit.isSuccess ? .done : .error)
        statusChangedAt = clock.now() // also when an already "done" session exits
        return status
    }

    // MARK: Evaluation

    /// Seconds since the last output.
    public var quietDuration: TimeInterval {
        max(0, clock.now().timeIntervalSince(lastOutputAt))
    }

    /// The meaningful lines at the bottom of the stripped output stream (fallback when no
    /// screen snapshot is available).
    public var recentStreamLines: [String] {
        Array(TerminalText.meaningfulLines(tail).suffix(Self.inspectedLineCount))
    }

    /// Re-evaluate the status now.
    ///
    /// - Parameter screenLines: optional snapshot of the rendered terminal screen (top to
    ///   bottom). It is more reliable than the raw stream for full-screen TUIs, so it is
    ///   preferred when given. Lines are cleaned the same way as stream text.
    @discardableResult
    public func evaluate(screenLines: [String]? = nil) -> SessionStatus {
        if exitStatus != nil {
            return status
        }

        let screen = screenLines.map {
            Array(TerminalText.meaningfulLines($0.joined(separator: "\n")).suffix(Self.inspectedLineCount))
        }
        if let screen, let request = PromptRule.visibleAnswerRequest(in: screen) {
            return waitForInput(request)
        }

        let quiet = quietDuration
        guard quiet >= configuration.waitingQuietThreshold else {
            waitingReason = nil
            setStatus(.working)
            return status
        }

        let lines = screen ?? recentStreamLines

        if configuration.busyRules.contains(where: { $0.firstMatch(in: lines) != nil }) {
            waitingReason = nil
            setStatus(.working)
            return status
        }

        if configuration.inputBoxRules.contains(where: { $0.firstMatch(in: lines) != nil }) {
            waitingReason = nil
            setStatus(resolveReadyStatus())
            return status
        }

        for rule in configuration.waitingRules {
            if let line = rule.firstMatch(in: lines) {
                return waitForInput(line)
            }
        }

        waitingReason = nil
        if configuration.inputPromptRules.contains(where: { $0.firstMatch(in: lines) != nil }) {
            setStatus(resolveReadyStatus())
            return status
        }
        setStatus(quiet >= configuration.idleQuietThreshold ? resolveReadyStatus() : .working)
        return status
    }

    // MARK: Private

    /// Bottom lines inspected by the rules (each rule further limits itself with `lineWindow`).
    static let inspectedLineCount = 16

    private func waitForInput(_ line: String) -> SessionStatus {
        waitingReason = line.trimmingCharacters(in: .whitespaces)
        setStatus(.waiting)
        return status
    }

    /// Updates `lastOutputAt` unless the output is a repaint or echo. Returns whether it counted.
    private func noteOutput() -> Bool {
        if isInOutputGrace {
            return false
        }
        outputGraceUntil = nil
        lastOutputAt = clock.now()
        return true
    }

    private func setStatus(_ newStatus: SessionStatus) {
        guard newStatus != status else { return }
        let leavingPrompt = (status == .idle || status == .done) && (newStatus == .working || newStatus == .waiting)
        if leavingPrompt, exitStatus == nil {
            taskStartedAt = clock.now()
        }
        status = newStatus
        statusChangedAt = clock.now()
    }

    /// Back at the prompt: decides between `.idle` and `.done`, closing the current task.
    private func resolveReadyStatus() -> SessionStatus {
        if let start = taskStartedAt {
            let duration = clock.now().timeIntervalSince(start)
            if duration >= configuration.minimumTaskDuration {
                readyStatus = .done
                completedTaskCount += 1
                lastTaskDuration = duration
            }
            taskStartedAt = nil
        }
        return readyStatus
    }

    private func appendToTail(_ text: String) {
        guard !text.isEmpty else { return }
        tail += text
        // Trim lazily (at 2x capacity) so we don't copy the string on every chunk.
        if tail.utf8.count > configuration.tailCapacity * 2 {
            tail = String(tail.suffix(configuration.tailCapacity))
        }
    }
}

/// UTF-8 chunk boundary helper.
enum UTF8Boundary {
    /// Length of the longest prefix that does not end in the middle of a multi-byte sequence.
    /// Invalid bytes are treated as complete (they decode to U+FFFD).
    static func completePrefixLength(_ bytes: [UInt8]) -> Int {
        let count = bytes.count
        guard count > 0 else { return 0 }
        // Look back at most 3 bytes for the lead byte of the final sequence.
        var index = count - 1
        var continuationBytes = 0
        while index >= 0, continuationBytes < 3, bytes[index] & 0b1100_0000 == 0b1000_0000 {
            continuationBytes += 1
            index -= 1
        }
        guard index >= 0 else { return count }
        let lead = bytes[index]
        let expectedLength: Int
        switch lead {
        case 0x00...0x7F: expectedLength = 1
        case 0xC0...0xDF: expectedLength = 2
        case 0xE0...0xEF: expectedLength = 3
        case 0xF0...0xF7: expectedLength = 4
        default: return count // invalid lead byte: let the decoder replace it
        }
        let available = count - index
        return available < expectedLength ? index : count
    }
}
