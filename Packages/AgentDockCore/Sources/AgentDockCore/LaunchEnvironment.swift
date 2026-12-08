import Foundation

public struct ProcessLaunch: Equatable, Sendable {
    public var executable: String
    public var arguments: [String]
    public var environment: [String]
    public var workingDirectory: String

    public init(executable: String, arguments: [String], environment: [String], workingDirectory: String) {
        self.executable = executable
        self.arguments = arguments
        self.environment = environment
        self.workingDirectory = workingDirectory
    }
}

public enum LaunchEnvironment {
    /// Directories a GUI app on macOS often misses when it is launched from Finder.
    public static let extraPathDirectories = [
        "/opt/homebrew/bin",
        "/usr/local/bin",
        "/usr/bin",
        "/bin",
        "/usr/sbin",
        "/sbin",
    ]

    public static func mergedPath(existing: String?, home: String) -> String {
        var parts: [String] = []
        func append(_ value: String) {
            let trimmed = value.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !parts.contains(trimmed) else { return }
            parts.append(trimmed)
        }
        if let existing {
            for part in existing.split(separator: ":", omittingEmptySubsequences: true) {
                append(String(part))
            }
        }
        for directory in extraPathDirectories {
            append(directory)
        }
        if !home.isEmpty {
            append((home.hasSuffix("/") ? String(home.dropLast()) : home) + "/.local/bin")
        }
        return parts.joined(separator: ":")
    }

    /// `KEY=value` pairs for the child. Replaces a missing or `dumb` TERM so full-screen CLIs can draw.
    public static func variables(parent: [String: String], home: String) -> [String] {
        var values = parent
        if values["TERM"] == nil || values["TERM"] == "dumb" {
            values["TERM"] = "xterm-256color"
        }
        if (values["HOME"] ?? "").isEmpty, !home.isEmpty {
            values["HOME"] = home
        }
        let homeDirectory = values["HOME"] ?? home
        values["PATH"] = mergedPath(existing: values["PATH"], home: homeDirectory)
        if (values["LANG"] ?? "").isEmpty {
            values["LANG"] = "en_US.UTF-8"
        }
        return values.keys.sorted().map { "\($0)=\(values[$0] ?? "")" }
    }
}
