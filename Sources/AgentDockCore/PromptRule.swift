import Foundation

/// One regular-expression heuristic applied to the last few meaningful lines of the screen.
public struct PromptRule {
    /// Short identifier, handy for debugging and tests.
    public let name: String
    /// The regular expression source (NSRegularExpression syntax).
    public let pattern: String
    /// How many of the *last* meaningful lines the rule looks at (1 = only the bottom line).
    public let lineWindow: Int

    let regex: NSRegularExpression

    /// Returns nil if `pattern` is not a valid regular expression.
    public init?(name: String, pattern: String, lineWindow: Int, caseInsensitive: Bool = false) {
        guard let regex = try? NSRegularExpression(
            pattern: pattern,
            options: caseInsensitive ? [.caseInsensitive] : []
        ) else {
            return nil
        }
        self.name = name
        self.pattern = pattern
        self.lineWindow = max(1, lineWindow)
        self.regex = regex
    }

    /// Returns the first line (searching from the bottom up) within the window that matches.
    public func firstMatch(in lines: [String]) -> String? {
        for line in lines.suffix(lineWindow).reversed() where matches(line) {
            return line
        }
        return nil
    }

    public func matches(_ line: String) -> Bool {
        let range = NSRange(line.startIndex..<line.endIndex, in: line)
        return regex.firstMatch(in: line, options: [], range: range) != nil
    }
}

extension PromptRule {
    /// Built-in rule that must compile; crashes loudly in development if a literal is wrong.
    static func builtIn(_ name: String, _ pattern: String, lines: Int, caseInsensitive: Bool = false) -> PromptRule {
        guard let rule = PromptRule(name: name, pattern: pattern, lineWindow: lines, caseInsensitive: caseInsensitive) else {
            preconditionFailure("Invalid built-in PromptRule pattern: \(pattern)")
        }
        return rule
    }

    /// Phrases and prompt shapes that mean "the agent is waiting for you" once output is quiet.
    public static let defaultWaitingRules: [PromptRule] = [
        // Claude Code's idle input box hint.
        builtIn("claude-shortcuts-hint", #"\? for shortcuts"#, lines: 8),
        // Permission / confirmation questions.
        builtIn("do-you-want", #"\bdo you want to\b"#, lines: 12, caseInsensitive: true),
        builtIn("would-you-like", #"\bwould you like to\b"#, lines: 12, caseInsensitive: true),
        builtIn("yes-no", #"[\[(]\s*y(es)?\s*/\s*n(o)?\s*[\])]"#, lines: 6, caseInsensitive: true),
        builtIn("approve", #"\bApprove\b"#, lines: 12),
        builtIn("allow", #"\ballow (this|once|always|command|for this session)\b"#, lines: 12, caseInsensitive: true),
        builtIn("press-enter", #"\bpress enter\b"#, lines: 6, caseInsensitive: true),
        builtIn("waiting-for-input", #"\bwaiting for (your )?(input|approval|confirmation)\b"#, lines: 6, caseInsensitive: true),
        // Generic chat-style input hints (Gemini CLI, Codex, ...).
        builtIn("type-your-message", #"\btype your message\b"#, lines: 8, caseInsensitive: true),
        builtIn("send-newline-hint", #"⏎\s*send\b"#, lines: 4, caseInsensitive: true),
        // A prompt character at the start of one of the bottom lines, optionally inside a box: "❯", "> ", "│ > ".
        builtIn("prompt-char-line", #"^[\s│┃|]*(❯|›|»|>)(\s|$)"#, lines: 4),
        // A shell-ish prompt at the very end of the bottom line: "... $", "... %", "... ❯".
        builtIn("trailing-prompt-char", #"(\$|%|#|❯|>)$"#, lines: 1),
        // A question on one of the last few lines (options such as "1. Yes / 2. No" may follow it).
        builtIn("trailing-question", #"\?$"#, lines: 4)
    ]

    /// Phrases that mean "still busy" even if the output happens to be quiet for a moment.
    /// Deliberately narrow: "Esc to cancel" appears in permission dialogs, so it is *not* a busy hint.
    public static let defaultBusyRules: [PromptRule] = [
        builtIn("esc-to-interrupt", #"\besc to interrupt\b"#, lines: 4, caseInsensitive: true),
        builtIn("ctrl-c-to-interrupt", #"\bctrl\s*\+?\s*c to interrupt\b"#, lines: 4, caseInsensitive: true)
    ]
}
