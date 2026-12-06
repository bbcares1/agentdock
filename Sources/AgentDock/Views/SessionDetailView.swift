import SwiftUI
import AgentDockCore

/// The selected session: its terminal, plus a waiting bar with quick replies when it needs you.
@MainActor
struct SessionDetailView: View {
    let session: SessionController

    var body: some View {
        VStack(spacing: 0) {
            TerminalHostView(session: session)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: session.terminalView.nativeBackgroundColor))
            if session.status == .waiting {
                WaitingBar(session: session)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if session.status.isFinished {
                FinishedBar(session: session)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: session.status)
    }
}

/// "Waiting for you · 1 m 12 s", the detected prompt line, quick-reply chips and a reply field.
/// Every action here sends keystrokes only when clicked; nothing is ever sent automatically.
@MainActor
struct WaitingBar: View {
    let session: SessionController
    @State private var reply = ""
    @FocusState private var replyFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                HStack(spacing: 6) {
                    Circle().fill(Color.orange).frame(width: 8, height: 8)
                    Text("Waiting for you · \(DurationFormatting.precise(context.date.timeIntervalSince(session.statusChangedAt)))")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.orange)
                        .monospacedDigit()
                    if let reason = session.waitingReason {
                        Text(reason)
                            .font(.system(.callout, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Spacer(minLength: 0)
                }
            }

            HStack(spacing: 8) {
                ForEach(QuickReply.allCases) { quick in
                    Button {
                        session.send(quick.keys)
                    } label: {
                        HStack(spacing: 6) {
                            Text(quick.title)
                            Text(quick.keyHint).foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(quick == .approve ? Color.orange : Color.gray)
                    .controlSize(.large)
                    .help(quick.helpText)
                }

                HStack(spacing: 6) {
                    TextField("Reply to \(session.agent.displayName) without leaving this tab", text: $reply)
                        .textFieldStyle(.plain)
                        .focused($replyFocused)
                        .onSubmit(sendReply)
                    Button(action: sendReply) {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.title2)
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(Color.accentColor)
                    .disabled(reply.isEmpty)
                    .help("Send reply and press Return")
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(nsColor: .separatorColor)))
            }
        }
        .padding(12)
        .background(Color.orange.opacity(0.10))
        .overlay(alignment: .top) {
            Rectangle().fill(Color.orange).frame(height: 1.5).pulsing(true)
        }
    }

    private func sendReply() {
        let text = reply
        guard !text.isEmpty else { return }
        session.sendReply(text)
        reply = ""
    }
}

/// Shown under the terminal after the process exits.
@MainActor
struct FinishedBar: View {
    let session: SessionController

    private var message: String {
        if session.status == .done {
            return "\(session.agent.displayName) finished."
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

#if DEBUG
#Preview("Waiting bar") {
    WaitingBar(session: PreviewData.waitingSession())
        .frame(width: 760)
}
#endif
