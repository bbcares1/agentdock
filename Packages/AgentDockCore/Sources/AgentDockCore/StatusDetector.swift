import Foundation

/// One observation of a session, with the clock injected so tests don't sleep.
public struct StatusObservation: Equatable, Sendable {
    public var output: String
    public var lastOutputAt: Date?
    public var now: Date
    public var process: ProcessLiveness

    public init(output: String, lastOutputAt: Date?, now: Date, process: ProcessLiveness) {
        self.output = output
        self.lastOutputAt = lastOutputAt
        self.now = now
        self.process = process
    }
}

/// What the last screen looks like, when the heuristic decides the agent is waiting.
public struct PromptReading: Equatable, Sendable {
    public var isPrompt: Bool
    public var question: String?
    public var command: String?

    public init(isPrompt: Bool, question: String?, command: String?) {
        self.isPrompt = isPrompt
        self.question = question
        self.command = command
    }

    public static let empty = PromptReading(isPrompt: false, question: nil, command: nil)
}

public struct StatusVerdict: Equatable, Sendable {
    public var status: SessionStatus
    public var reading: PromptReading
    public var exitCode: Int32?

    public init(status: SessionStatus, reading: PromptReading, exitCode: Int32?) {
        self.status = status
        self.reading = reading
        self.exitCode = exitCode
    }
}

/// Decides working / waiting / done / error from process state and terminal text.
///
/// A running process is waiting only when both of these are true:
/// the visible output has been idle for `waitingIdleThreshold`, and the last
/// non-empty line looks like a prompt or a question. Exit code 0 is done.
/// Any other exit is an error. Cursor-move and color sequences are not activity.
public struct StatusDetector: Equatable, Sendable {
    public var waitingIdleThreshold: TimeInterval

    public static let defaultThreshold: TimeInterval = 2.5

    public init(waitingIdleThreshold: TimeInterval = StatusDetector.defaultThreshold) {
        self.waitingIdleThreshold = waitingIdleThreshold
    }

    public func evaluate(_ observation: StatusObservation) -> StatusVerdict {
        let reading = PromptMatcher.reading(from: observation.output)
        switch observation.process {
        case .notStarted:
            return StatusVerdict(status: .done, reading: reading, exitCode: nil)
        case .exited(let code):
            let status: SessionStatus = code == 0 ? .done : .error
            return StatusVerdict(status: status, reading: reading, exitCode: code)
        case .running:
            let idle = observation.lastOutputAt.map { observation.now.timeIntervalSince($0) } ?? 0
            let waiting = observation.lastOutputAt != nil
                && idle >= waitingIdleThreshold
                && reading.isPrompt
            return StatusVerdict(status: waiting ? .waiting : .working, reading: reading, exitCode: nil)
        }
    }
}

public enum PromptMatcher {
    private static let promptGlyphs: Set<Character> = ["$", "#", "%", ">", "❯", "›", "➜", "λ"]
    private static let commandWords: Set<String> = [
        "go", "npm", "pnpm", "yarn", "swift", "cargo", "make", "pytest", "python", "python3",
        "git", "ls", "cd", "cat", "rm", "cp", "mv", "mkdir", "curl", "brew", "pod",
        "xcodebuild", "bash", "sh", "zsh", "node", "ruby", "bundle", "docker", "kubectl", "sudo",
    ]

    public static func isPromptLike(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty {
            return false
        }
        let lower = trimmed.lowercased()
        let phrases = ["[y/n]", "(y/n)", "[yes/no]", "(yes/no)", "yes/no", "press enter", "press return", "press any key"]
        if phrases.contains(where: { lower.contains($0) }) {
            return true
        }
        if trimmed.hasSuffix("?") {
            return true
        }
        if let last = trimmed.last, promptGlyphs.contains(last) {
            return true
        }
        return false
    }

    public static func reading(from raw: String) -> PromptReading {
        let lines = TerminalText.lines(from: raw)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard let last = lines.last, isPromptLike(last) else {
            return .empty
        }
        let shellOnly = isShellGlyphOnly(last)
        let question = shellOnly ? nil : last
        let command = lines.dropLast().reversed().prefix(4).compactMap { line -> String? in
            looksLikeCommand(line) ? line : nil
        }.first
        return PromptReading(isPrompt: true, question: question, command: command)
    }

    private static func isShellGlyphOnly(_ line: String) -> Bool {
        guard let last = line.last, promptGlyphs.contains(last) else { return false }
        if line.hasSuffix("?") { return false }
        let lower = line.lowercased()
        if lower.contains("y/n") || lower.contains("yes/no") || lower.contains("press ") {
            return false
        }
        return true
    }

    static func looksLikeCommand(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.count >= 2, trimmed.count <= 180 else { return false }
        if trimmed.hasSuffix(".") || trimmed.hasSuffix("?") || trimmed.hasSuffix("!") || trimmed.hasSuffix(":") {
            return false
        }
        let lower = trimmed.lowercased()
        if lower.contains(" the ") || lower.contains(" i ") {
            return false
        }
        let words = trimmed.split(whereSeparator: { $0 == " " || $0 == "\t" })
        guard let first = words.first, words.count <= 14 else { return false }
        let head = String(first)
        if head.hasPrefix("./") || head.hasPrefix("/") || head.hasPrefix("~") || head.hasPrefix("~/") {
            return true
        }
        return commandWords.contains(head.lowercased())
    }
}
