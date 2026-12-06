import Foundation

/// How a session's process ended.
public enum ExitStatus: Equatable {
    /// Normal exit with the given code (0-255).
    case exited(code: Int32)
    /// Killed by a signal.
    case signaled(signal: Int32)
    /// The exit status is unknown (e.g. an I/O error ended the session).
    case unknown

    /// Decodes a raw `waitpid` status word, as SwiftTerm's `LocalProcess` reports it
    /// on macOS. Mirrors the C macros: WIFEXITED(s) = (s & 0x7f) == 0,
    /// WEXITSTATUS(s) = (s >> 8) & 0xff, WTERMSIG(s) = s & 0x7f.
    public init(rawWaitStatus: Int32?) {
        guard let raw = rawWaitStatus else {
            self = .unknown
            return
        }
        let low = raw & 0x7F
        if low == 0 {
            self = .exited(code: (raw >> 8) & 0xFF)
        } else if low == 0x7F {
            // WIFSTOPPED: not an exit. Treat as unknown rather than guessing.
            self = .unknown
        } else {
            self = .signaled(signal: low)
        }
    }

    public var isSuccess: Bool {
        self == .exited(code: 0)
    }

    /// Short human description: "exit code 1", "killed by signal 9", "exited".
    public var shortDescription: String {
        switch self {
        case .exited(let code):
            return "exit code \(code)"
        case .signaled(let signal):
            return "killed by signal \(signal)"
        case .unknown:
            return "exited"
        }
    }
}
