import AgentDockCore
import SwiftUI

struct SidebarView: View {
    @Bindable var store: SessionStore

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: 52)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    ForEach(store.groups) { group in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(group.name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 12)
                            ForEach(group.sessions) { session in
                                SidebarRow(
                                    session: session,
                                    selected: store.selection == session.id,
                                    detail: StatusText.sidebarDetail(
                                        agent: session.agentName,
                                        status: session.status,
                                        elapsed: store.now.timeIntervalSince(session.statusSince),
                                        exitCode: session.exitCode
                                    )
                                )
                                .contextMenu {
                                    Button("Rename") { store.beginRename(id: session.id) }
                                    Button("Restart") { store.restart(id: session.id) }
                                    Divider()
                                    Button("Close", role: .destructive) { store.requestClose(id: session.id) }
                                }
                                .onTapGesture { store.selection = session.id }
                            }
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 12)
            }
            Button {
                store.isPresentingNewSession = true
            } label: {
                Label("New session", systemImage: "plus")
                    .font(.body.weight(.semibold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.accentColor)
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .frame(minWidth: 260, idealWidth: 300, maxWidth: 360)
        .background(Theme.sidebar)
    }
}

private struct SidebarRow: View {
    var session: LiveSession
    var selected: Bool
    var detail: String

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            StatusDot(status: session.status, diameter: 12, breathes: session.status == .waiting)
            VStack(alignment: .leading, spacing: 2) {
                Text(session.name)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(session.status == .waiting ? Color.orange : Color.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(selected ? Color.primary.opacity(0.12) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(session.status == .waiting ? Color.orange.opacity(0.85) : Color.clear, lineWidth: 1.5)
        )
        .modifier(WaitingGlow(active: session.status == .waiting))
        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
