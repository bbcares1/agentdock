import AgentDockCore
import SwiftUI

struct MainWindow: View {
    @Bindable var store: SessionStore

    var body: some View {
        HStack(spacing: 0) {
            SidebarView(store: store)
            Rectangle()
                .fill(Color.secondary.opacity(0.25))
                .frame(width: 1)
            VStack(spacing: 0) {
                titleBar
                if store.sessions.isEmpty {
                    emptyState
                } else {
                    SessionTabBar(store: store)
                    if let session = store.selectedSession {
                        TerminalPane(store: store, session: session)
                    }
                }
                statusBar
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.canvas)
        }
        .background(Theme.sidebar)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $store.isPresentingNewSession) {
            NewSessionSheet(store: store)
                .preferredColorScheme(.dark)
        }
        .alert("Rename session", isPresented: renamePresented) {
            TextField("Name", text: $store.renameText)
            Button("Cancel", role: .cancel) {}
            Button("Rename") { store.commitRename() }
        } message: {
            Text("Shows in the sidebar and on the tab.")
        }
        .confirmationDialog(
            "Close this session?",
            isPresented: Binding(
                get: { store.pendingCloseID != nil },
                set: { if !$0 { store.pendingCloseID = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Stop and close", role: .destructive) {
                if let id = store.pendingCloseID {
                    store.close(id: id)
                }
            }
            Button("Cancel", role: .cancel) { store.pendingCloseID = nil }
        } message: {
            Text("The agent process stops. A git worktree, if this session made one, stays on disk.")
        }
        .onAppear {
            guard !store.illustrative else { return }
            // The window has to exist before this runs. Notification Center and
            // NSApp are not touched from App.init; doing that deadlocks launch
            // and the Dock icon bounces forever.
            DispatchQueue.main.async {
                AppLaunch.finishIfNeeded(store: store)
            }
        }
    }

    private var renamePresented: Binding<Bool> {
        Binding(
            get: { store.renameTarget != nil },
            set: { if !$0 { store.renameTarget = nil } }
        )
    }

    private var titleBar: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            if let session = store.selectedSession {
                Text(session.name)
                    .font(.title3.weight(.semibold))
                Text("\(session.projectName) · \(session.agentName)")
                    .font(.body)
                    .foregroundStyle(.secondary)
            } else {
                Text("AgentDock")
                    .font(.title3.weight(.semibold))
            }
            Spacer()
            if store.counts.waiting > 0 {
                Button(action: store.jumpToWaiting) {
                    HStack(spacing: 6) {
                        StatusDot(status: .waiting, diameter: 8, breathes: true)
                        Text("\(store.counts.waiting) waiting")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.orange)
                        Text("⌘J")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.orange.opacity(0.18)))
                }
                .buttonStyle(.plain)
                .help("Jump to the session that is waiting")
            }
        }
        .padding(.horizontal, 20)
        .frame(height: 52)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "terminal")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text("No sessions yet")
                .font(.title3.weight(.semibold))
            Text("Start a terminal agent in a folder. It shows up here as a tab.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("New session") { store.isPresentingNewSession = true }
                .buttonStyle(.borderedProminent)
                .padding(.top, 4)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(32)
    }

    private var statusBar: some View {
        HStack(spacing: 16) {
            StatusCountLabel(status: .working, text: "\(store.counts.working) working")
            StatusCountLabel(status: .waiting, text: "\(store.counts.waiting) waiting")
            StatusCountLabel(status: .done, text: "\(store.counts.done) done")
            StatusCountLabel(status: .error, text: "\(store.counts.error) error")
            Spacer()
            if store.illustrative {
                Text("Illustrative data · \(store.sessions.count) sessions")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else if !store.sessions.isEmpty {
                Text("\(store.sessions.count) sessions")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 36)
        .background(Theme.canvas)
    }
}
