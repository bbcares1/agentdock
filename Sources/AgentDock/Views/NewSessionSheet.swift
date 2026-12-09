import SwiftUI
import AppKit
import AgentDockCore

/// "New session": pick an agent, a folder and a name.
@MainActor
struct NewSessionSheet: View {
    let model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var selectedAgentID: String = AgentKind.claudeCode.id
    @State private var folder: URL?
    @State private var name = ""
    @State private var nameWasEdited = false
    @State private var useWorktree = false

    private var selectedAgent: AgentKind {
        AgentKind.builtIn.first { $0.id == selectedAgentID } ?? .claudeCode
    }

    private var availableAgents: [AgentKind] {
        AgentKind.builtIn.filter { model.availability(of: $0).isAvailable }
    }

    private var orderedAgents: [AgentKind] {
        availableAgents + AgentKind.builtIn.filter { !model.availability(of: $0).isAvailable }
    }

    private var canStart: Bool {
        folder != nil && model.availability(of: selectedAgent).isAvailable
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("New session")
                    .font(.title2.weight(.semibold))
                Text("Pick an agent, point it at a folder, and give the session a name.")
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 8) {
                fieldLabel("Agent")
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                        ForEach(orderedAgents) { agent in
                            let availability = model.availability(of: agent)
                            AgentCard(
                                agent: agent,
                                availability: availability,
                                isSelected: availability.isAvailable && agent.id == selectedAgentID
                            ) {
                                selectedAgentID = agent.id
                            }
                        }
                    }
                    .padding(2)
                }
                .frame(height: 194)
            }

            VStack(alignment: .leading, spacing: 8) {
                fieldLabel("Folder")
                HStack(spacing: 8) {
                    Text(folder.map { ($0.path as NSString).abbreviatingWithTildeInPath } ?? "No folder chosen")
                        .font(.system(.body, design: .monospaced))
                        .foregroundStyle(folder == nil ? Color.secondary : Color.primary)
                        .lineLimit(1)
                        .truncationMode(.head)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button("Choose…", action: chooseFolder)
                }
                .padding(.leading, 10)
                .padding(.trailing, 4)
                .padding(.vertical, 4)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color(nsColor: .separatorColor)))
            }

            VStack(alignment: .leading, spacing: 6) {
                fieldLabel("Session name")
                TextField("e.g. Fix flaky retry test", text: Binding(
                    get: { name },
                    set: { name = $0; nameWasEdited = true }
                ))
                .textFieldStyle(.roundedBorder)
                Text("Shows in the sidebar and on the tab.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Toggle(isOn: $useWorktree) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Use a separate git worktree")
                    Text("Not available yet in this version.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .toggleStyle(.switch)
            .disabled(true)
            .help("Planned: run the agent in its own git worktree so its edits stay away from your working copy.")

            HStack {
                if model.availability(of: selectedAgent) == .unavailable && availableAgents.isEmpty {
                    Label("No agent CLIs were found by your login shell.", systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .controlSize(.large)
                Button {
                    start()
                } label: {
                    Text("Start session  ⏎")
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!canStart)
            }
        }
        .padding(24)
        .frame(width: 640)
        .onAppear {
            model.refreshAgentAvailability()
            preselectFirstAvailableAgent()
            prefillRememberedFolder()
        }
        .onChange(of: model.agentAvailability) { _, _ in
            preselectFirstAvailableAgent()
        }
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.secondary)
    }

    /// If the current choice is not installed, move to the first agent that is.
    private func preselectFirstAvailableAgent() {
        guard !model.availability(of: selectedAgent).isAvailable else { return }
        if let firstAvailable = availableAgents.first {
            selectedAgentID = firstAvailable.id
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = "Choose"
        panel.message = "Choose the project folder the agent will work in."
        // Always the remembered folder (or its parent if it's gone), shared by every sheet.
        if let start = lastDirectory.panelStartDirectory(directoryExists: Self.directoryExists) {
            panel.directoryURL = start
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        lastDirectory.save(url)
        useFolder(url)
    }

    /// Shows the last chosen folder when the sheet opens, but only if it still exists.
    private func prefillRememberedFolder() {
        guard folder == nil,
              let remembered = lastDirectory.existingFolder(directoryExists: Self.directoryExists) else { return }
        useFolder(remembered)
    }

    private func useFolder(_ url: URL) {
        folder = url
        if !nameWasEdited || name.isEmpty {
            name = url.lastPathComponent
            nameWasEdited = false
        }
    }

    private var lastDirectory: LastSessionDirectory {
        LastSessionDirectory(defaults: .standard)
    }

    nonisolated private static func directoryExists(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    private func start() {
        guard let folder, canStart else { return }
        model.createSession(name: name, agent: selectedAgent, folder: folder)
        dismiss()
    }
}

/// A selectable card: radio circle, agent name, availability.
@MainActor
struct AgentCard: View {
    let agent: AgentKind
    let availability: AgentAvailability
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            HStack(spacing: 10) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(agent.displayName)
                        .font(.body.weight(.semibold))
                    Text(availability.label)
                        .font(.caption)
                        .foregroundStyle(availability.isAvailable ? Color.green : Color.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 9)
                    .fill(isSelected ? Color.accentColor.opacity(0.15) : Color.primary.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9)
                    .stroke(isSelected ? Color.accentColor : Color(nsColor: .separatorColor), lineWidth: isSelected ? 2 : 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
        .disabled(!availability.isAvailable)
        .help(helpText)
    }

    private var helpText: String {
        switch availability {
        case .checking:
            return "Looking for \(agent.executable) in your login shell."
        case .available:
            return "Runs \(agent.commandWords.joined(separator: " ")) through your login shell."
        case .unavailable:
            return "\(agent.executable) was not found by your login shell."
        }
    }
}

#if DEBUG
#Preview("New session sheet") {
    NewSessionSheet(model: PreviewData.model())
}
#endif
