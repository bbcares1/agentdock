import SwiftUI
import AgentDockCore

/// The selected session: its terminal, plus a short note once the process has exited.
///
/// Nothing is added under the terminal while a session waits: the user answers in the CLI
/// itself, and changing the terminal's height would make the agent repaint its screen.
@MainActor
struct SessionDetailView: View {
    let session: SessionController

    var body: some View {
        VStack(spacing: 0) {
            TerminalHostView(session: session)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: session.terminalView.nativeBackgroundColor))
            if session.hasExited {
                FinishedBar(session: session)
            }
        }
    }
}

/// Shown under the terminal after the process exits.
@MainActor
struct FinishedBar: View {
    let session: SessionController

    private var message: String {
        if session.status == .done {
            return "\(session.agent.displayName) exited."
        }
        return "\(session.agent.displayName) stopped: \(session.exitStatus?.shortDescription ?? "error")."
    }

    var body: some View {
        HStack(spacing: 8) {
            StatusDot(status: session.status, size: 8)
            Text(message)
                .font(.callout)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(session.status.color.opacity(0.10))
    }
}
