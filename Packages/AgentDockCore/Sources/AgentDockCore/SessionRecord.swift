import Foundation

/// What is saved between launches. Runtime status is not saved; a restored session stays stopped until Restart.
public struct SessionRecord: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var agentID: String
    public var executablePath: String
    public var folderPath: String
    public var workingDirectory: String
    public var usesWorktree: Bool
    public var createdAt: Date

    public init(
        id: UUID,
        name: String,
        agentID: String,
        executablePath: String,
        folderPath: String,
        workingDirectory: String,
        usesWorktree: Bool,
        createdAt: Date
    ) {
        self.id = id
        self.name = name
        self.agentID = agentID
        self.executablePath = executablePath
        self.folderPath = folderPath
        self.workingDirectory = workingDirectory
        self.usesWorktree = usesWorktree
        self.createdAt = createdAt
    }

    public var projectName: String {
        ProjectName.from(folderPath: folderPath)
    }

    public var agentName: String {
        AgentCatalog.displayName(id: agentID)
    }
}
