import SwiftUI
import AppKit
import AgentDockCore

/// The menu bar extra's label: the template app mark, a dot in the most urgent color,
/// and the waiting count.
@MainActor
struct MenuBarLabel: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let summary = model.summary
        let waiting = summary.count(.waiting)
        HStack(spacing: 3) {
            Image(nsImage: MenuBarIcon.mark)
                .renderingMode(.template)
                .frame(width: 18, height: 18)
                .accessibilityLabel("AgentDock")
            Image(nsImage: MenuBarIcon.dot(color: summary.mostUrgent?.nsColor))
            if waiting > 0 {
                Text("\(waiting)")
            }
        }
        .onAppear {
            // The label lives as long as the app, so it is a reliable place to register a
            // way to reopen the main window from non-SwiftUI code (notification actions).
            model.openMainWindow = { openWindow(id: MainWindowID.value) }
        }
    }
}

/// Dropdown (`.menuBarExtraStyle(.window)`): count chips, Needs you / Running / Finished, footer.
@MainActor
struct MenuBarContentView: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    private var needsYou: [SessionController] { model.sessions.filter { $0.status == .waiting } }
    private var running: [SessionController] { model.sessions.filter { $0.status == .working } }
    private var finished: [SessionController] {
        model.sessions.filter { $0.status == .idle || $0.status == .done || $0.status == .error }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            chips
                .padding(10)
            Divider()

            if model.sessions.isEmpty {
                Text("No sessions. Start one with New session…")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(12)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        section("Needs you", needsYou)
                        section("Running", running)
                        section("Finished", finished)
                    }
                    .padding(.vertical, 6)
                }
                .frame(maxHeight: 420)
            }

            Divider()
            footer
                .padding(.vertical, 4)
        }
        .frame(width: 380)
    }

    // MARK: Pieces

    private var chips: some View {
        let summary = model.summary
        return HStack(spacing: 6) {
            CountChip(status: .waiting, count: summary.count(.waiting), label: "waiting")
            CountChip(status: .working, count: summary.count(.working), label: "working")
            CountChip(status: .done, count: summary.count(.done) + summary.count(.idle), label: "done")
            CountChip(status: .error, count: summary.count(.error), label: "error")
        }
    }

    @ViewBuilder
    private func section(_ title: String, _ sessions: [SessionController]) -> some View {
        if !sessions.isEmpty {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .padding(.top, 6)
            ForEach(sessions) { session in
                MenuSessionRow(
                    session: session,
                    shortcutIndex: model.sessions.firstIndex { $0.id == session.id },
                    jump: { jump(to: session) }
                )
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 0) {
            MenuFooterButton(title: "Open AgentDock", shortcut: "⌘O") {
                openMain()
            }
            MenuFooterButton(title: "New session…", shortcut: "⌘N") {
                openMain()
                // During the welcome / permission screens there's no sessions UI to show it in.
                if model.isMainUIActive {
                    model.isShowingNewSession = true
                }
            }
            if model.areNotificationsPaused {
                MenuFooterButton(title: "Resume notifications", shortcut: nil) {
                    model.resumeNotifications()
                }
            } else {
                MenuFooterButton(title: "Pause notifications for 1 hour", shortcut: nil) {
                    model.pauseNotifications(for: 3_600)
                }
            }
            MenuFooterButton(title: "Quit AgentDock", shortcut: "⌘Q") {
                NSApp.terminate(nil)
            }
        }
    }

    private func openMain() {
        openWindow(id: MainWindowID.value)
        model.bringMainWindowForward()
    }

    private func jump(to session: SessionController) {
        openWindow(id: MainWindowID.value)
        model.jump(to: session.id)
    }
}

@MainActor
struct MenuSessionRow: View {
    let session: SessionController
    let shortcutIndex: Int?
    let jump: () -> Void
    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 10) {
            StatusDot(status: session.status, size: 8)
            VStack(alignment: .leading, spacing: 1) {
                Text(session.name)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(detail(now: context.date))
                        .font(.caption)
                        .foregroundStyle(session.status == .waiting ? Color.orange : Color.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 6)
            if session.status == .waiting {
                // Approve here is an explicit user click; it only sends Return.
                Button("Approve") { session.send(QuickReply.approve.keys) }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.orange)
                    .controlSize(.small)
                    .help(QuickReply.approve.helpText)
                Button("Jump to", action: jump)
                    .controlSize(.small)
            } else if let shortcutIndex, let label = QuickNavShortcuts.label(forIndex: shortcutIndex) {
                Text(label)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(session.status == .waiting
                      ? Color.orange.opacity(0.15)
                      : (isHovering ? Color.primary.opacity(0.08) : Color.clear))
        )
        .padding(.horizontal, 4)
        .contentShape(Rectangle())
        .onTapGesture(perform: jump)
        .onHover { isHovering = $0 }
    }

    private func detail(now: Date) -> String {
        let elapsed = DurationFormatting.compact(now.timeIntervalSince(session.statusChangedAt))
        var parts = [session.agent.displayName, session.project]
        switch session.status {
        case .error:
            parts.append(session.exitStatus?.shortDescription ?? "error")
        case .done:
            parts.append("\(elapsed) ago")
        default:
            parts.append(elapsed)
        }
        return parts.joined(separator: " · ")
    }
}

struct MenuFooterButton: View {
    let title: String
    let shortcut: String?
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer()
                if let shortcut {
                    Text(shortcut).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(isHovering ? Color.accentColor.opacity(0.85) : Color.clear)
                    .padding(.horizontal, 4)
            )
            .foregroundStyle(isHovering ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
    }
}

#if DEBUG
#Preview("Menu bar dropdown") {
    MenuBarContentView(model: PreviewData.model())
}
#endif
