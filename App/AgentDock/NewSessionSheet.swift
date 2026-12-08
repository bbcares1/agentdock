import AgentDockCore
import SwiftUI

struct NewSessionSheet: View {
    @Bindable var store: SessionStore
    var validatesPaths: Bool = true

    @Environment(\.dismiss) private var dismiss
    @State private var agents: [ResolvedAgent]
    @State private var selectedAgentID: String?
    @State private var folderPath: String
    @State private var name: String
    @State private var nameWasEdited: Bool
    @State private var useWorktree = true
    @State private var isGitRepository: Bool?
    @State private var isStarting = false
    @State private var errorMessage: String?
    private let locksAgents: Bool

    init(
        store: SessionStore,
        initialAgents: [ResolvedAgent]? = nil,
        initialFolder: String = "",
        initialName: String = "",
        validatesPaths: Bool = true
    ) {
        self.store = store
        self.validatesPaths = validatesPaths
        _agents = State(initialValue: initialAgents ?? [])
        _selectedAgentID = State(initialValue: initialAgents?.first(where: \.isAvailable)?.definition.id)
        _folderPath = State(initialValue: initialFolder)
        _name = State(initialValue: initialName)
        _nameWasEdited = State(initialValue: !initialName.isEmpty)
        locksAgents = initialAgents != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 6) {
                Text("New session")
                    .font(.title.weight(.semibold))
                Text("Pick an agent, point it at a folder, and give the session a name.")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 10) {
                fieldLabel("Agent")
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(agents, id: \.definition.id) { agent in
                        agentCard(agent)
                    }
                }
                if !agents.isEmpty && agents.allSatisfy({ !$0.isAvailable }) {
                    Text("Install a coding agent and make sure its command is on your PATH.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                fieldLabel("Folder")
                HStack(spacing: 8) {
                    Text(folderPath.isEmpty ? "Choose a folder" : PathDisplay.abbreviate(folderPath, home: NSHomeDirectory()))
                        .font(.system(.body, design: .monospaced))
                        .foregroundStyle(folderPath.isEmpty ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
                        .lineLimit(1)
                    Spacer()
                    Button("Choose…") { chooseFolder() }
                        .buttonStyle(.bordered)
                }
                .padding(.leading, 14)
                .padding(.trailing, 6)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.field))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.secondary.opacity(0.45), lineWidth: 1.5))
            }

            VStack(alignment: .leading, spacing: 10) {
                fieldLabel("Session name")
                TextField("Fix flaky retry test", text: nameBinding)
                    .textFieldStyle(.plain)
                    .font(.body)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.field))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.secondary.opacity(0.45), lineWidth: 1.5))
                Text("Shows in the sidebar and on the tab. You can rename it later.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Use a separate git worktree")
                        .font(.body.weight(.medium))
                    Text(worktreeFootnote)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 12)
                Toggle("Use a separate git worktree", isOn: $useWorktree)
                    .labelsHidden()
                    .tint(.green)
                    .disabled(isGitRepository == false)
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(isStarting ? "Starting…" : "Start session  ⏎") { begin() }
                    .buttonStyle(.borderedProminent)
                    .disabled(!canStart)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(32)
        .frame(width: 680)
        .background(Theme.canvas)
        .task { loadAgentsIfNeeded() }
        .task(id: folderPath) { await refreshGitState() }
    }

    private var canStart: Bool {
        guard !isStarting, let agent = selectedAgent, agent.isAvailable else { return false }
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        guard !folderPath.isEmpty else { return false }
        if validatesPaths && !FileManager.default.fileExists(atPath: folderPath) {
            return false
        }
        return true
    }

    private var nameBinding: Binding<String> {
        Binding(
            get: { name },
            set: { newValue in
                name = newValue
                nameWasEdited = true
            }
        )
    }

    private var selectedAgent: ResolvedAgent? {
        agents.first { $0.definition.id == selectedAgentID }
    }

    private var worktreeFootnote: String {
        if isGitRepository == false {
            return "This folder is not a git checkout, so the agent will use it directly."
        }
        return "Keeps this agent’s edits away from your working copy."
    }

    private func fieldLabel(_ title: String) -> some View {
        Text(title)
            .font(.body.weight(.semibold))
            .foregroundStyle(.secondary)
    }

    private func agentCard(_ agent: ResolvedAgent) -> some View {
        let selected = agent.definition.id == selectedAgentID && agent.isAvailable
        return Button {
            selectedAgentID = agent.definition.id
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .stroke(selected ? Color.accentColor : Color.secondary, lineWidth: 2)
                    if selected {
                        Circle()
                            .fill(Color.accentColor)
                            .padding(4)
                    }
                }
                .frame(width: 18, height: 18)
                VStack(alignment: .leading, spacing: 2) {
                    Text(agent.definition.displayName)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(agent.statusLine)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(selected ? Color.accentColor.opacity(0.16) : Theme.field)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(selected ? Color.accentColor : Color.secondary.opacity(0.45), lineWidth: selected ? 2 : 1.5)
            )
        }
        .buttonStyle(.plain)
        .disabled(!agent.isAvailable)
        .opacity(agent.isAvailable ? 1 : 0.55)
    }

    private func loadAgentsIfNeeded() {
        guard !locksAgents else { return }
        let path = LaunchEnvironment.mergedPath(
            existing: ProcessInfo.processInfo.environment["PATH"],
            home: NSHomeDirectory()
        )
        let resolved = AgentLocator.resolve(path: path) { candidate in
            FileManager.default.isExecutableFile(atPath: candidate)
        }
        agents = resolved
        if selectedAgentID == nil {
            selectedAgentID = resolved.first(where: \.isAvailable)?.definition.id
        }
    }

    private func chooseFolder() {
        guard let path = FolderPicker.choose(startingAt: folderPath.isEmpty ? nil : folderPath) else { return }
        folderPath = path
        if !nameWasEdited || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            name = ProjectName.from(folderPath: path)
        }
    }

    private func refreshGitState() async {
        guard validatesPaths else {
            isGitRepository = true
            return
        }
        guard !folderPath.isEmpty else {
            isGitRepository = nil
            return
        }
        let git = await WorktreeCreator.isRepository(folderPath)
        guard folderPath == self.folderPath else { return }
        isGitRepository = git
        if !git {
            useWorktree = false
        }
    }

    private func begin() {
        guard let agent = selectedAgent, let executable = agent.executablePath else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isStarting = true
        errorMessage = nil
        let folder = folderPath
        let wantsWorktree = useWorktree
        Task {
            do {
                let prepared = try await prepareDirectory(folder: folder, name: trimmed, wantsWorktree: wantsWorktree)
                let record = SessionRecord(
                    id: prepared.id,
                    name: trimmed,
                    agentID: agent.definition.id,
                    executablePath: executable,
                    folderPath: folder,
                    workingDirectory: prepared.directory,
                    usesWorktree: prepared.usesWorktree,
                    createdAt: Date()
                )
                store.add(record: record)
                store.isPresentingNewSession = false
                isStarting = false
            } catch {
                errorMessage = error.localizedDescription
                isStarting = false
            }
        }
    }

    private func prepareDirectory(folder: String, name: String, wantsWorktree: Bool) async throws -> (id: UUID, directory: String, usesWorktree: Bool) {
        let id = UUID()
        guard wantsWorktree else { return (id, folder, false) }
        let git = await WorktreeCreator.isRepository(folder)
        guard git else {
            throw WorktreeError(message: "This folder is not a git repository, so a worktree was not created.")
        }
        let root = WorktreeCreator.storageRoot()
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let plan = WorktreePlan.make(
            sourceDirectory: folder,
            storageRoot: root.path,
            sessionName: name,
            sessionID: id
        )
        try await WorktreeCreator.add(plan)
        return (id, plan.worktreePath, true)
    }
}

#if DEBUG
#Preview("New session") {
    NewSessionSheet(
        store: SessionStore(persistence: .memory, seeded: [], now: Date()),
        initialAgents: PreviewSamples.agents,
        initialFolder: "/Users/me/code/api-gateway",
        initialName: "Fix flaky retry test",
        validatesPaths: false
    )
    .preferredColorScheme(.dark)
}
#endif
