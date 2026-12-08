import AgentDockCore
import SwiftUI

struct WaitingOverlay: View {
    @Bindable var store: SessionStore
    var session: LiveSession

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            promptCard
            actionRow
            replyField
        }
        .padding(16)
    }

    private var promptCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                StatusDot(status: .waiting, diameter: 10, breathes: true)
                Text(StatusText.waitingHeadline(elapsed: store.now.timeIntervalSince(session.statusSince)))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.orange)
            }
            Text(session.reading.question ?? "The agent is waiting for input.")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.primary)
            if let command = session.reading.command {
                Text(command)
                    .font(.system(.body, design: .monospaced))
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.black.opacity(0.65)))
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.orange.opacity(0.12))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.orange, lineWidth: 2)
        )
    }

    private var actionRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("Approve  ⏎", prominent: true) {
                    store.sendKey(.return, to: session.id)
                }
                .help("Sends Return to the terminal.")
                chip("Deny  ⎋", prominent: false) {
                    store.sendKey(.escape, to: session.id)
                }
                .help("Sends Escape to the terminal.")
                chip("Approve for this session", prominent: false) {
                    store.sendKey(.return, to: session.id)
                }
                .help("Sends Return once. AgentDock does not approve a later prompt on its own.")
                chip("Ask why", prominent: false) {
                    store.prefillReply(sessionID: session.id, text: "Why? ")
                }
                Button("Always allow in this folder") {
                    store.sendKey(.return, to: session.id)
                }
                .buttonStyle(.plain)
                .font(.body.weight(.medium))
                .foregroundStyle(Color.accentColor)
                .help("Sends Return once. AgentDock does not remember an allow rule.")
            }
        }
    }

    private var replyField: some View {
        HStack(spacing: 8) {
            TextField("Reply to \(session.agentName) without leaving this tab", text: replyBinding)
                .textFieldStyle(.plain)
                .font(.body)
                .onSubmit { store.sendReply(sessionID: session.id) }
            Button {
                store.sendReply(sessionID: session.id)
            } label: {
                Image(systemName: "arrow.up")
                    .font(.body.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Color.accentColor))
            }
            .buttonStyle(.plain)
            .disabled(session.replyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .help("Send reply")
        }
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.field))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.secondary.opacity(0.35), lineWidth: 1)
        )
    }

    private var replyBinding: Binding<String> {
        Binding(
            get: { session.replyDraft },
            set: { session.replyDraft = $0 }
        )
    }

    private func chip(_ title: String, prominent: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(.plain)
            .font(.body.weight(.semibold))
            .foregroundStyle(prominent ? Theme.onAccent : Color.primary)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(prominent ? Color.orange : Theme.chip)
            )
    }
}
