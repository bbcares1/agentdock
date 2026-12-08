import AgentDockCore
import SwiftUI

struct SessionTabBar: View {
    @Bindable var store: SessionStore

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(store.sessions) { session in
                    SessionTab(session: session, active: store.selection == session.id)
                        .onTapGesture { store.selection = session.id }
                        .contextMenu {
                            Button("Rename") { store.beginRename(id: session.id) }
                            Button("Restart") { store.restart(id: session.id) }
                            Button("Close", role: .destructive) { store.requestClose(id: session.id) }
                        }
                }
                Button {
                    store.isPresentingNewSession = true
                } label: {
                    Image(systemName: "plus")
                        .font(.body.weight(.semibold))
                        .frame(width: 36, height: 32)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("New session")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .background(Theme.canvas)
    }
}

private struct SessionTab: View {
    var session: LiveSession
    var active: Bool

    var body: some View {
        HStack(spacing: 8) {
            StatusDot(status: session.status, diameter: 8, breathes: session.status == .waiting)
            Text(session.name)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .foregroundStyle(.primary)
        .background {
            if active {
                TopRoundedRectangle(radius: 10)
                    .fill(Theme.tint(session.status).opacity(session.status == .waiting ? 0.28 : 0.16))
            }
        }
        .overlay {
            if active {
                TopRoundedRectangle(radius: 10)
                    .stroke(Theme.tint(session.status), lineWidth: session.status == .waiting ? 2 : 1)
            }
        }
        .modifier(WaitingGlow(active: session.status == .waiting))
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}
