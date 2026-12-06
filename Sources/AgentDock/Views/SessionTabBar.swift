import SwiftUI
import AgentDockCore

/// Horizontal tabs for open sessions. The waiting tab glows orange and breathes.
@MainActor
struct SessionTabBar: View {
    @Bindable var model: AppModel

    var body: some View {
        HStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(model.sessions) { session in
                        SessionTab(
                            session: session,
                            isSelected: session.id == model.selectedSessionID,
                            select: { model.selectedSessionID = session.id },
                            close: { model.closeSession(session.id) }
                        )
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
            }
            Button {
                model.isShowingNewSession = true
            } label: {
                Image(systemName: "plus")
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.borderless)
            .help("New session (⌘N)")
            .padding(.trailing, 10)
        }
        .background(.bar)
    }
}

@MainActor
struct SessionTab: View {
    let session: SessionController
    let isSelected: Bool
    let select: () -> Void
    let close: () -> Void
    @State private var isHovering = false

    private var isWaiting: Bool { session.status == .waiting }

    private var closeHelp: String {
        session.status.isFinished ? "Remove session" : "Close session (terminates the agent)"
    }

    var body: some View {
        HStack(spacing: 6) {
            StatusDot(status: session.status, size: 8)
            Text(session.name)
                .font(.callout.weight(isSelected ? .semibold : .regular))
                .foregroundStyle(isWaiting ? AnyShapeStyle(Color.orange) : (isSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary)))
                .lineLimit(1)
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .frame(width: 14, height: 14)
            }
            .buttonStyle(.borderless)
            .opacity(isHovering || isSelected ? 1 : 0)
            .help(closeHelp)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background {
            RoundedRectangle(cornerRadius: 7)
                .fill(isSelected ? Color.primary.opacity(0.08) : (isWaiting ? Color.orange.opacity(0.12) : .clear))
        }
        .overlay {
            if isWaiting {
                RoundedRectangle(cornerRadius: 7)
                    .stroke(Color.orange, lineWidth: 1.5)
                    .shadow(color: .orange.opacity(0.8), radius: 4)
                    .pulsing(true)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: select)
        .onHover { isHovering = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
    }
}

#if DEBUG
#Preview("Tab bar") {
    SessionTabBar(model: PreviewData.model())
        .frame(width: 760)
}
#endif
