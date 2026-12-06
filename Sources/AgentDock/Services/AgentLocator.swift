import Foundation
import AgentDockCore

/// Whether an agent CLI can be found on the user's PATH.
enum AgentAvailability: Equatable {
    case checking
    case available(path: String)
    case notFound

    var label: String {
        switch self {
        case .checking: return "Checking…"
        case .available: return "Ready on this Mac"
        case .notFound: return "Not found on your PATH"
        }
    }

    var isNotFound: Bool { self == .notFound }
}

/// Resolves agent binaries through the user's login shell (`command -v`), off the main thread,
/// so the result matches what they would see in their own terminal.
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

    /// Resolves one binary. Runs a login + interactive shell, so it can take a moment;
    /// always call from a background task.
    static func resolve(binary: String, shellPath: String, timeout: TimeInterval = 10) -> AgentAvailability {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: shellPath)
        process.arguments = ShellCommand.loginShellArguments(script: ShellCommand.availabilityScript(binary: binary))
        process.standardInput = FileHandle.nullDevice
        let stdout = Pipe()
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            return .notFound
        }

        // Kill the shell if a start-up file hangs (e.g. waits for input).
        let deadline = DispatchTime.now() + timeout
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: deadline) {
            if process.isRunning {
                process.terminate()
            }
        }

        // Read to EOF before waiting, so a chatty rc file cannot fill the pipe and deadlock.
        let data = stdout.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        let output = String(decoding: data, as: UTF8.self)
        if let path = ShellCommand.parseAvailabilityOutput(output) {
            return .available(path: path)
        }
        return .notFound
    }

    /// Resolves all given agents concurrently on background dispatch queues (the work blocks
    /// on a child process, so it stays off Swift's cooperative thread pool).
    static func resolveAll(_ agents: [AgentKind], shellPath: String) async -> [String: AgentAvailability] {
        let requests = agents.map { (id: $0.id, binary: $0.executable) }
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                var results: [String: AgentAvailability] = [:]
                let lock = NSLock()
                DispatchQueue.concurrentPerform(iterations: requests.count) { index in
                    let request = requests[index]
                    let availability = AgentLocator.resolve(binary: request.binary, shellPath: shellPath)
                    lock.lock()
                    results[request.id] = availability
                    lock.unlock()
                }
                continuation.resume(returning: results)
            }
        }
    }
}
