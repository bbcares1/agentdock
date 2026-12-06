import SwiftUI
import AgentDockCore

/// Sidebar | (tab bar, terminal, status bar), with a "N waiting" pill and a
/// "Go to Session" (⌘J) button in the toolbar.
@MainActor
struct MainWindowView: View {
    @Bindable var model: AppModel

    var body: some View {
        NavigationSplitView {
            SidebarView(model: model)
        } detail: {
            VStack(spacing: 0) {
                if model.sessions.isEmpty {
                    EmptyStateView(model: model)
                } else {
                    SessionTabBar(model: model)
                    Divider()
                    if let session = model.selectedSession {
                        SessionDetailView(session: session)
                    } else {
                        ContentUnavailableView("Select a session", systemImage: "sidebar.left",
                                               description: Text("Pick a session in the sidebar or a tab above."))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                Divider()
                StatusBarView(model: model)
            }
        }
        .navigationTitle(model.selectedSession?.name ?? "AgentDock")
        .navigationSubtitle(subtitle)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                WaitingPill(count: model.summary.count(.waiting)) {
                    model.jumpToNextWaiting()
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    QuickNavController.shared.toggle()
                } label: {
                    Label("Go to Session", systemImage: "rectangle.stack")
                }
                .help("Go to a session (⌘J). ⌘1–⌘9 jump straight to the first nine.")
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    model.isShowingNewSession = true
                } label: {
                    Label("New Session", systemImage: "plus")
                }
                .help("New session (⌘N)")
            }
        }
        .sheet(isPresented: $model.isShowingNewSession) {
            NewSessionSheet(model: model)
        }
        .frame(minWidth: 820, minHeight: 520)
    }

    private var subtitle: String {
        guard let session = model.selectedSession else { return "" }
        return "\(session.project) · \(session.agent.displayName)"
    }
}

/// Toolbar pill "● 1 waiting ⌥⌘J". Hidden when nobody is waiting. (⌘J opens quick navigation.)
struct WaitingPill: View {
    let count: Int
    let action: () -> Void

    var body: some View {
        if count > 0 {
            Button(action: action) {
                HStack(spacing: 6) {
                    Circle().fill(Color.orange).frame(width: 8, height: 8)
                    Text("\(count) waiting").fontWeight(.semibold)
                    Text("⌥⌘J").foregroundStyle(.secondary)
                }
                .foregroundStyle(.orange)
                .padding(.horizontal, 10)
                .padding(.vertical, 3)
                .background(Color.orange.opacity(0.18), in: Capsule())
                .pulsing(true)
            }
            .buttonStyle(.plain)
            .help("Jump to the next session waiting for you (⌥⌘J)")
        }
    }
}

/// "● 2 working  ● 1 waiting  ● 1 done  ● 1 error ……… 5 sessions"
@MainActor
struct StatusBarView: View {
    let model: AppModel

    var body: some View {
        let summary = model.summary
        HStack(spacing: 14) {
            item(.working, summary.count(.working), "working")
            item(.waiting, summary.count(.waiting), "waiting")
            if summary.count(.idle) > 0 {
                item(.idle, summary.count(.idle), "idle")
            }
            item(.done, summary.count(.done), "done")
            item(.error, summary.count(.error), "error")
            Spacer()
            if model.areNotificationsPaused {
                Label("Notifications paused", systemImage: "bell.slash")
                    .labelStyle(.titleAndIcon)
            }
            Text(summary.total == 1 ? "1 session" : "\(summary.total) sessions")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.bar)
    }

    private func item(_ status: SessionStatus, _ count: Int, _ label: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(status.color).frame(width: 7, height: 7)
            Text("\(count) \(label)").monospacedDigit()
        }
    }
}

/// First-launch / no-sessions state. The shipped app never shows fake sessions.
@MainActor
struct EmptyStateView: View {
    let model: AppModel

    var body: some View {
        ContentUnavailableView {
            Label("No sessions yet", systemImage: "terminal")
        } description: {
            Text("Start Claude Code, Codex, Cursor CLI or Gemini CLI in a project folder.\nAgentDock lights up orange when one of them needs you.")
        } actions: {
            Button("New Session…") {
                model.isShowingNewSession = true
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#if DEBUG
#Preview("Main window") {
    MainWindowView(model: PreviewData.model())
        .frame(width: 1100, height: 680)
}

#Preview("Empty state") {
    MainWindowView(model: AppModel(live: false))
        .frame(width: 900, height: 560)
}
#endif
