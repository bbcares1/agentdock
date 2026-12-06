import SwiftUI
import AgentDockCore

/// Sessions grouped by project, each row with a status light, name and "Agent · Status time".
@MainActor
struct SidebarView: View {
    @Bindable var model: AppModel

    var body: some View {
        List(selection: $model.selectedSessionID) {
            ForEach(model.sessionsByProject) { group in
                Section(group.project) {
                    ForEach(group.sessions) { session in
                        SidebarRow(session: session)
                            .tag(session.id)
                            .contextMenu {
                                Button("Reveal in Finder") {
                                    NSWorkspace.shared.activateFileViewerSelecting([session.folder])
                                }
                                Divider()
                                if session.status.isFinished {
                                    Button("Remove Session", role: .destructive) {
                                        model.closeSession(session.id)
                                    }
                                } else {
                                    Button("Close Session (Stops the Agent)", role: .destructive) {
                                        model.closeSession(session.id)
                                    }
                                }
                            }
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            HStack {
                Button {
                    model.isShowingNewSession = true
                } label: {
                    Label("New session", systemImage: "plus")
                }
                .buttonStyle(.borderless)
                .foregroundStyle(Color.accentColor)
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .navigationSplitViewColumnWidth(min: 200, ideal: 250, max: 360)
    }
}

@MainActor
struct SidebarRow: View {
    let session: SessionController

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            HStack(spacing: 8) {
                StatusDot(status: session.status, size: 9)
                    .pulsing(session.status == .waiting)
                VStack(alignment: .leading, spacing: 2) {
                    Text(session.name)
                        .font(.body.weight(.medium))
                        .lineLimit(1)
                    Text(session.subtitle(now: context.date))
                        .font(.caption)
                        .foregroundStyle(session.status == .waiting ? AnyShapeStyle(Color.orange) : AnyShapeStyle(.secondary))
                        .lineLimit(1)
                }
            }
            .padding(.vertical, 3)
        }
        .help(session.displayPath)
    }
}

#if DEBUG
#Preview("Sidebar") {
    NavigationSplitView {
        SidebarView(model: PreviewData.model())
    } detail: {
        Text("Detail")
    }
    .frame(width: 700, height: 480)
}
#endif
