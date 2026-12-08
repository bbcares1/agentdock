import Foundation

public struct AgentDefinition: Identifiable, Equatable, Sendable, Codable {
    public var id: String
    public var displayName: String
    public var executableNames: [String]

    public init(id: String, displayName: String, executableNames: [String]) {
        self.id = id
        self.displayName = displayName
        self.executableNames = executableNames
    }
}

public enum AgentCatalog {
    public static let known: [AgentDefinition] = [
        AgentDefinition(id: "claude", displayName: "Claude Code", executableNames: ["claude"]),
        AgentDefinition(id: "codex", displayName: "Codex", executableNames: ["codex"]),
        AgentDefinition(id: "cursor", displayName: "Cursor CLI", executableNames: ["agent", "cursor-agent"]),
        AgentDefinition(id: "gemini", displayName: "Gemini CLI", executableNames: ["gemini"]),
    ]

    public static func definition(id: String) -> AgentDefinition? {
        known.first { $0.id == id }
    }

    public static func displayName(id: String) -> String {
        definition(id: id)?.displayName ?? id
    }
}

public struct ResolvedAgent: Equatable, Sendable {
    public var definition: AgentDefinition
    public var executablePath: String?

    public init(definition: AgentDefinition, executablePath: String?) {
        self.definition = definition
        self.executablePath = executablePath
    }

    public var isAvailable: Bool { executablePath != nil }

    public var statusLine: String {
        isAvailable ? "Ready on this Mac" : "Not found on your PATH"
    }
}

public enum AgentLocator {
    /// Resolves each agent against `PATH`. `isExecutable` is injected so this stays free of the disk.
    public static func resolve(
        agents: [AgentDefinition] = AgentCatalog.known,
        path: String,
        isExecutable: (String) -> Bool
    ) -> [ResolvedAgent] {
        let directories = path.split(separator: ":", omittingEmptySubsequences: true).map(String.init)
        return agents.map { agent in
            var found: String?
            search: for name in agent.executableNames {
                for directory in directories {
                    let candidate = URL(fileURLWithPath: directory).appendingPathComponent(name).path
                    if isExecutable(candidate) {
                        found = candidate
                        break search
                    }
                }
            }
            return ResolvedAgent(definition: agent, executablePath: found)
        }
    }
}
