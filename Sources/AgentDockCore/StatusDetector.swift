import Foundation

/// Tunables for `StatusDetector`.
public struct StatusDetectorConfiguration {
    /// Output must be quiet for at least this long before a prompt-like screen counts as "waiting".
    public var waitingQuietThreshold: TimeInterval
    /// Output quiet for this long *without* a recognised prompt counts as "idle".
    public var idleQuietThreshold: TimeInterval
    /// How many characters of stripped output to keep for the stream-based fallback.
    public var tailCapacity: Int
    /// Rules that indicate the agent is waiting for the user.
    public var waitingRules: [PromptRule]
    /// Rules that veto "waiting" because the agent says it is still busy.
    public var busyRules: [PromptRule]

    public init(
        waitingQuietThreshold: TimeInterval = 1.5,
        idleQuietThreshold: TimeInterval = 30,
        tailCapacity: Int = 8_192,
        waitingRules: [PromptRule] = PromptRule.defaultWaitingRules,
        busyRules: [PromptRule] = PromptRule.defaultBusyRules
    ) {
        self.waitingQuietThreshold = waitingQuietThreshold
        self.idleQuietThreshold = max(idleQuietThreshold, waitingQuietThreshold)
        self.tailCapacity = max(256, tailCapacity)
        self.waitingRules = waitingRules
        self.busyRules = busyRules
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
/// 2. Output within the last `waitingQuietThreshold` seconds -> `.working`.
/// 3. A busy rule matches the bottom lines (e.g. "esc to interrupt") -> `.working`.
/// 4. A waiting rule matches the bottom lines -> `.waiting`.
/// 5. Quiet for at least `idleQuietThreshold` -> `.idle`.
/// 6. Otherwise -> `.working` (a short pause in output).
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

    public init(configuration: StatusDetectorConfiguration = .default, clock: TimeSource = SystemTimeSource()) {
        self.configuration = configuration
        self.clock = clock
        let now = clock.now()
        self.statusChangedAt = now
        self.lastOutputAt = now
    }

    // MARK: Input

    /// Feed raw PTY bytes. Incomplete UTF-8 sequences at the end are held until the next chunk.
    public func ingest<Bytes: Sequence>(_ bytes: Bytes) where Bytes.Element == UInt8 {
        guard exitStatus == nil else { return }
        let before = pendingUTF8.count
        pendingUTF8.append(contentsOf: bytes)
        let added = pendingUTF8.count - before
        guard added > 0 else { return }
        bytesReceived += added
        lastOutputAt = clock.now()

        let completeCount = UTF8Boundary.completePrefixLength(pendingUTF8)
        guard completeCount > 0 else { return }
        let text = String(decoding: pendingUTF8[0..<completeCount], as: UTF8.self)
        pendingUTF8.removeFirst(completeCount)
        appendToTail(stripper.strip(text))
    }

    /// Feed already-decoded output (tests, or hosts that decode themselves).
    public func ingest(text: String) {
        guard exitStatus == nil, !text.isEmpty else { return }
        bytesReceived += text.utf8.count
        lastOutputAt = clock.now()
        appendToTail(stripper.strip(text))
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
        setStatus(exit.isSuccess ? .done : .error)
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

        let quiet = quietDuration
        guard quiet >= configuration.waitingQuietThreshold else {
            waitingReason = nil
            setStatus(.working)
            return status
        }

        let lines: [String]
        if let screenLines {
            lines = Array(TerminalText.meaningfulLines(screenLines.joined(separator: "\n")).suffix(Self.inspectedLineCount))
        } else {
            lines = recentStreamLines
        }

        if configuration.busyRules.contains(where: { $0.firstMatch(in: lines) != nil }) {
            waitingReason = nil
            setStatus(.working)
            return status
        }

        for rule in configuration.waitingRules {
            if let line = rule.firstMatch(in: lines) {
                waitingReason = line.trimmingCharacters(in: .whitespaces)
                setStatus(.waiting)
                return status
            }
        }

        waitingReason = nil
        setStatus(quiet >= configuration.idleQuietThreshold ? .idle : .working)
        return status
    }

    // MARK: Private

    /// Bottom lines inspected by the rules (each rule further limits itself with `lineWindow`).
    static let inspectedLineCount = 16

    private func setStatus(_ newStatus: SessionStatus) {
        if newStatus != status {
            status = newStatus
            statusChangedAt = clock.now()
        }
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
