import Foundation

/// A terminal coding agent AgentDock knows how to launch.
public struct AgentKind: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public let displayName: String
    /// Binary name resolved on the user's PATH (through their login shell).
    public let executable: String
    /// Extra arguments passed to the binary.
    public let arguments: [String]

    public init(id: String, displayName: String, executable: String, arguments: [String] = []) {
        self.id = id
        self.displayName = displayName
        self.executable = executable
        self.arguments = arguments
    }

    /// The command line (binary + arguments) as a list of words.
    public var commandWords: [String] {
        [executable] + arguments
    }

    public static let claudeCode = AgentKind(id: "claude-code", displayName: "Claude Code", executable: "claude")
    public static let codex = AgentKind(id: "codex", displayName: "Codex", executable: "codex")
    public static let cursorCLI = AgentKind(id: "cursor-cli", displayName: "Cursor CLI", executable: "cursor-agent")
    public static let geminiCLI = AgentKind(id: "gemini-cli", displayName: "Gemini CLI", executable: "gemini")

    /// The agents offered in the New Session sheet, in display order.
    public static let builtIn: [AgentKind] = [
        .claudeCode,
        .codex,
        AgentKind(id: "grok", displayName: "Grok", executable: "grok"),
        .cursorCLI,
        AgentKind(id: "github-copilot", displayName: "GitHub Copilot", executable: "copilot"),
        AgentKind(id: "muse", displayName: "Muse", executable: "muse"),
        AgentKind(id: "deepseek-harness", displayName: "DeepSeek Harness", executable: "dsh", arguments: ["tui"]),
        AgentKind(id: "zcode", displayName: "ZCode", executable: "zcode"),
        AgentKind(id: "opencode", displayName: "OpenCode", executable: "opencode"),
        AgentKind(id: "mimo-code", displayName: "MiMo Code", executable: "mimo"),
        AgentKind(id: "amp", displayName: "Amp", executable: "amp"),
        AgentKind(id: "openclaude", displayName: "OpenClaude", executable: "openclaude"),
        AgentKind(id: "antigravity", displayName: "Antigravity", executable: "agy"),
        AgentKind(id: "pi", displayName: "Pi", executable: "pi"),
        AgentKind(id: "oh-my-pi", displayName: "oh-my-pi", executable: "omp"),
        AgentKind(id: "hermes-agent", displayName: "Hermes Agent", executable: "hermes"),
        AgentKind(id: "devin", displayName: "Devin", executable: "devin"),
        AgentKind(id: "goose", displayName: "Goose", executable: "goose", arguments: ["session"]),
        AgentKind(id: "auggie", displayName: "Auggie", executable: "auggie"),
        AgentKind(id: "autohand-code", displayName: "Autohand Code", executable: "autohand"),
        AgentKind(id: "charm", displayName: "Charm", executable: "crush"),
        AgentKind(id: "cline", displayName: "Cline", executable: "cline"),
        AgentKind(id: "codebuddy", displayName: "CodeBuddy", executable: "codebuddy"),
        AgentKind(id: "codebuff", displayName: "Codebuff", executable: "codebuff"),
        AgentKind(id: "freebuff", displayName: "Freebuff", executable: "freebuff"),
        AgentKind(id: "command-code", displayName: "Command Code", executable: "command-code"),
        AgentKind(id: "continue", displayName: "Continue", executable: "cn"),
        AgentKind(id: "droid", displayName: "Droid", executable: "droid"),
        AgentKind(id: "kilocode", displayName: "Kilocode", executable: "kilo"),
        AgentKind(id: "kimi", displayName: "Kimi", executable: "kimi"),
        AgentKind(id: "kiro", displayName: "Kiro", executable: "kiro-cli", arguments: ["chat"]),
        AgentKind(id: "mistral-vibe", displayName: "Mistral Vibe", executable: "vibe"),
        AgentKind(id: "qwen-code", displayName: "Qwen Code", executable: "qwen"),
        AgentKind(id: "rovo-dev", displayName: "Rovo Dev", executable: "acli", arguments: ["rovodev", "run"]),
        .geminiCLI
    ]
}

/// Builds shell command lines. Pure string manipulation, so it is unit-tested.
public enum ShellCommand {
    /// POSIX single-quote quoting: `it's` -> `'it'\''s'`. Safe for zsh, bash and sh.
    public static func quote(_ word: String) -> String {
        "'" + word.replacingOccurrences(of: "'", with: #"'\''"#) + "'"
    }

    /// The `-c` script that changes into `directory` and runs the agent.
    /// Example: `cd '/Users/me/code/api' && claude`
    ///
    /// The executable is left unquoted when it is a plain word, and `exec` is not used,
    /// so shell aliases and functions from the user's rc files still work (some agent
    /// installers define `claude` as an alias). The shell exits with the agent's status.
    public static func launchScript(directory: String, command: [String]) -> String {
        guard let executable = command.first else {
            return "cd \(quote(directory))"
        }
        let head = isPlainWord(executable) ? executable : quote(executable)
        let words = [head] + command.dropFirst().map(quote)
        return "cd \(quote(directory)) && " + words.joined(separator: " ")
    }

    /// True for words that need no quoting: letters, digits and `._/+-`, not starting with `-`.
    public static func isPlainWord(_ word: String) -> Bool {
        guard !word.isEmpty, !word.hasPrefix("-") else { return false }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._/+-")
        return word.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    /// Arguments for the user's login shell: login + interactive so PATH (including
    /// additions from ~/.zshrc such as nvm or Homebrew) matches their own terminal.
    public static func loginShellArguments(script: String) -> [String] {
        ["-l", "-i", "-c", script]
    }

    /// Marker that brackets the answer of `availabilityScript(binary:)`.
    public static let resolveMarker = "__AGENTDOCK_RESOLVED__"

    /// Script that prints the resolved location of `binary` between markers, or an empty answer.
    public static func availabilityScript(binary: String) -> String {
        "printf '\(resolveMarker)%s\(resolveMarker)\\n' \"$(command -v \(quote(binary)) 2>/dev/null)\""
    }

    /// Extracts the resolved path from the output of `availabilityScript(binary:)`.
    public static func parseAvailabilityOutput(_ output: String) -> String? {
        guard let start = output.range(of: resolveMarker) else { return nil }
        let rest = output[start.upperBound...]
        guard let end = rest.range(of: resolveMarker) else { return nil }
        let value = rest[..<end.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    // Distinguish results from any text written by shell startup files.
    private static let availabilityMarker = "__AGENTDOCK_AVAILABLE__"

    /// Looks up all binaries in one login shell without starting them.
    public static func availabilityScript(binaries: [String]) -> String {
        let checks = binaries.map { binary in
            let word = quote(binary)
            return "command -v \(word) >/dev/null 2>&1 && printf '\\n\(availabilityMarker)%s\\n' \(word)"
        }
        return (checks + ["true"]).joined(separator: "\n")
    }

    /// Returns the command names found by `availabilityScript(binaries:)`.
    public static func parseAvailableCommands(_ output: String) -> Set<String> {
        Set(output.split(whereSeparator: \.isNewline).compactMap { line in
            guard line.hasPrefix(availabilityMarker), line.count > availabilityMarker.count else { return nil }
            return String(line.dropFirst(availabilityMarker.count))
        })
    }
}
