import Foundation
import AgentDockCore
import SwiftTerm

/// Whether an agent CLI can be found by the user's login shell.
enum AgentAvailability: Equatable {
    case checking
    case available
    case unavailable

    var label: String {
        switch self {
        case .checking: return "Checking…"
        case .available: return "Available"
        case .unavailable: return "Unavailable"
        }
    }

    var isAvailable: Bool { self == .available }
}

/// Looks up all agent CLIs with one invocation of the user's login shell.
enum AgentLocator {
    /// The user's login shell from the password database, falling back to $SHELL, then zsh.
    static func loginShellPath() -> String {
        if let entry = getpwuid(getuid()), let shell = entry.pointee.pw_shell {
            let path = String(cString: shell)
            if !path.isEmpty, FileManager.default.isExecutableFile(atPath: path) {
                return path
            }
        }
        if let shell = ProcessInfo.processInfo.environment["SHELL"],
           FileManager.default.isExecutableFile(atPath: shell) {
            return shell
        }
        return "/bin/zsh"
    }

    /// Both detection and session launch start with the same environment.
    static func loginShellEnvironment(shellPath: String) -> [String: String] {
        let terminalVariables = Terminal.getEnvironmentVariables(termName: "xterm-256color", trueColor: true)
        var environment = [
            "SHELL": shellPath,
            "TERM_PROGRAM": "AgentDock",
            "PATH": "/usr/bin:/bin:/usr/sbin:/sbin"
        ]
        for variable in terminalVariables {
            let parts = variable.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            if parts.count == 2 {
                environment[String(parts[0])] = String(parts[1])
            }
        }
        return environment
    }

    static func resolveAll(_ agents: [AgentKind], shellPath: String) async -> [String: AgentAvailability] {
        guard !agents.isEmpty else { return [:] }
        let script = ShellCommand.availabilityScript(binaries: agents.map(\.executable))
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let found = availableCommands(script: script, shellPath: shellPath)
                let results = agents.map { agent in
                    (agent.id, found.contains(agent.executable) ? AgentAvailability.available : .unavailable)
                }
                continuation.resume(returning: Dictionary(uniqueKeysWithValues: results))
            }
        }
    }

    private static func availableCommands(script: String, shellPath: String) -> Set<String> {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: shellPath)
        process.arguments = ShellCommand.loginShellArguments(script: script)
        process.environment = loginShellEnvironment(shellPath: shellPath)
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        // A file avoids a full pipe or a background startup process holding it open.
        let outputURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        do {
            try Data().write(to: outputURL, options: .withoutOverwriting)
        } catch {
            return []
        }
        defer { try? FileManager.default.removeItem(at: outputURL) }

        do {
            let output = try FileHandle(forWritingTo: outputURL)
            defer { try? output.close() }
            process.standardOutput = output
            let finished = DispatchSemaphore(value: 0)
            process.terminationHandler = { _ in finished.signal() }
            try process.run()
            if finished.wait(timeout: .now() + 10) == .timedOut {
                if process.isRunning {
                    process.terminate()
                }
                return []
            }
            let data = try Data(contentsOf: outputURL)
            return ShellCommand.parseAvailableCommands(String(decoding: data, as: UTF8.self))
        } catch {
            return []
        }
    }
}
