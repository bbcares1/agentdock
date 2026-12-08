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

    private static let waitingForReply = builtIn(
        "waiting-for-reply",
        #"^[\s│┃|]*(?:[◆◇]\s*)?waiting for (?:(?:your\s+)?answers?|(?:your\s+|user\s+)?input|your\s+(?:reply|responses?))\s*(?::|[.…]*$)"#,
        lines: 6,
        caseInsensitive: true
    )

    private static let answerControls = builtIn(
        "answer-controls",
        #"\b(?:enter\s*:\s*submit|tab\s*:\s*next answer|esc\s*:\s*unselect)\b"#,
        lines: 1,
        caseInsensitive: true
    )

    /// A live answer dialog can still redraw an elapsed timer. Require its status line and
    /// a bottom-row answer control so quoted output above a newer prompt doesn't count.
    static func visibleAnswerRequest(in lines: [String]) -> String? {
        guard answerControls.firstMatch(in: lines) != nil else { return nil }
        return lines.dropLast().last(where: waitingForReply.matches)
    }

    /// Questions and approval dialogs: the agent cannot continue until you answer.
    /// A match (once output is quiet) means `.waiting`.
    public static let defaultWaitingRules: [PromptRule] = [
        // Permission / confirmation questions.
        builtIn("do-you-want", #"\bdo you want to\b"#, lines: 12, caseInsensitive: true),
        builtIn("would-you-like", #"\bwould you like to\b"#, lines: 12, caseInsensitive: true),
        builtIn("yes-no", #"[\[(]\s*y(es)?\s*/\s*n(o)?\s*[\])]"#, lines: 6, caseInsensitive: true),
        builtIn("approve", #"\bApprove\b"#, lines: 12),
        builtIn("allow", #"\ballow (this|once|always|command|for this session)\b"#, lines: 12, caseInsensitive: true),
        builtIn("press-enter", #"\bpress enter\b"#, lines: 6, caseInsensitive: true),
        builtIn("waiting-for-input", #"\bwaiting for (your )?(approval|confirmation)\b"#, lines: 6, caseInsensitive: true),
        waitingForReply,
        builtIn("answer-prompt", #"\b(?:type|enter) your (?:answer|reply|response)\b"#, lines: 6, caseInsensitive: true),
        // A selection menu with the cursor on a numbered option: "❯ 1. Yes", "│ › 2) No".
        builtIn("selected-option", #"^[\s│┃|]*(❯|›|»|>)\s*\d+[.)]\s"#, lines: 12),
        // Key hints under a selection menu: "Enter to select · ↑/↓ to navigate · Esc to cancel".
        builtIn("enter-to-select", #"\benter to (select|confirm|submit)\b"#, lines: 4, caseInsensitive: true),
        // A question on one of the last few lines (options such as "1. Yes / 2. No" may follow it).
        builtIn("trailing-question", #"\?$"#, lines: 4)
    ]

    /// Hints that only appear while an agent's own input box is open and empty, e.g. Claude
    /// Code's "? for shortcuts". They mean "ready for your next instruction" (`.idle`) and
    /// are checked *before* the waiting rules, so a question in the agent's last reply
    /// ("Want me to add tests?") does not count as waiting while its input box is open.
    public static let defaultInputBoxRules: [PromptRule] = [
        builtIn("claude-shortcuts-hint", #"\? for shortcuts"#, lines: 8),
        builtIn("type-your-message", #"\btype your message\b"#, lines: 8, caseInsensitive: true),
        builtIn("send-newline-hint", #"⏎\s*send\b"#, lines: 4, caseInsensitive: true)
    ]

    /// Bare prompt shapes. Checked *after* the waiting rules (a numbered menu also starts with
    /// "❯"); a match means `.idle`: the agent or shell is ready for a new command.
    public static let defaultInputPromptRules: [PromptRule] = [
        // A prompt character at the start of one of the bottom lines, optionally inside a box: "❯", "> ", "│ > ".
        builtIn("prompt-char-line", #"^[\s│┃|]*(❯|›|»|>)(\s|$)"#, lines: 4),
        // A shell-ish prompt at the very end of the bottom line: "... $", "... %", "... ❯".
        builtIn("trailing-prompt-char", #"(\$|%|#|❯|>)$"#, lines: 1)
    ]

    /// Phrases that mean "still busy" even if the output happens to be quiet for a moment.
    /// Deliberately narrow: "Esc to cancel" appears in permission dialogs, so it is *not* a busy hint.
    public static let defaultBusyRules: [PromptRule] = [
        builtIn("esc-to-interrupt", #"\besc to interrupt\b"#, lines: 4, caseInsensitive: true),
        builtIn("ctrl-c-to-interrupt", #"\bctrl\s*\+?\s*c to interrupt\b"#, lines: 4, caseInsensitive: true)
    ]
}
