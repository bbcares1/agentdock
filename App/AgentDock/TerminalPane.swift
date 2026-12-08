import AgentDockCore
import SwiftUI

struct TerminalPane: View {
    @Bindable var store: SessionStore
    var session: LiveSession

    var body: some View {
        ZStack(alignment: .bottom) {
            terminal
            if let launchError = session.launchError {
                Text(launchError)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.red.opacity(0.12))
                    .frame(maxHeight: .infinity, alignment: .top)
            }
            if session.status == .waiting {
                WaitingOverlay(store: store, session: session)
            }
        }
        .background(Color.black)
    }

    @ViewBuilder
    private var terminal: some View {
        if store.illustrative {
            #if DEBUG
            IllustrativeTerminal(session: session)
            #else
            Color.black
            #endif
        } else if session.shouldRun {
            TerminalHost(
                sessionID: session.id,
                launch: store.launch(for: session),
                token: session.launchToken,
                isSelected: store.selection == session.id
            )
        } else {
            NotRunningPlaceholder(session: session) {
                store.restart(id: session.id)
            }
        }
    }
}

private struct NotRunningPlaceholder: View {
    var session: LiveSession
    var restart: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            StatusDot(status: session.status, diameter: 14)
            Text(session.name)
                .font(.title3.weight(.semibold))
            Text(session.status == .error ? "This session stopped." : "This session is not running.")
                .font(.body)
                .foregroundStyle(.secondary)
            Button("Restart", action: restart)
                .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
    }
}
