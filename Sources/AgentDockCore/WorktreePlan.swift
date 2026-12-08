import Foundation

public struct WorktreePlan: Equatable, Sendable {
    public var sourceDirectory: String
    public var worktreePath: String
    public var branch: String

    public init(sourceDirectory: String, worktreePath: String, branch: String) {
        self.sourceDirectory = sourceDirectory
        self.worktreePath = worktreePath
        self.branch = branch
    }

    public var gitArguments: [String] {
        ["-C", sourceDirectory, "worktree", "add", "-b", branch, worktreePath]
    }

    public static func make(sourceDirectory: String, storageRoot: String, sessionName: String, sessionID: UUID) -> WorktreePlan {
        let slug = slugify(sessionName)
        let short = String(sessionID.uuidString.prefix(8)).lowercased()
        let branch = "agentdock/\(slug)-\(short)"
        let path = URL(fileURLWithPath: storageRoot).appendingPathComponent(short).path
        return WorktreePlan(sourceDirectory: sourceDirectory, worktreePath: path, branch: branch)
    }

    public static func slugify(_ name: String) -> String {
        let mapped = name.lowercased().map { character -> Character in
            if character.isLetter || character.isNumber {
                return character
            }
            return "-"
        }
        let parts = String(mapped).split(separator: "-").map(String.init)
        let slug = parts.joined(separator: "-")
        if slug.isEmpty {
            return "session"
        }
        return String(slug.prefix(40))
    }
}
