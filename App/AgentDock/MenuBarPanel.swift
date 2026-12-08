import AgentDockCore
import AppKit
import SwiftUI

struct MenuBarLabel: View {
    var status: SessionStatus
    var waitingCount: Int

    var body: some View {
        Image(nsImage: StatusIcon.image(status: status, waitingCount: waitingCount))
            .accessibilityLabel(waitingCount > 0 ? "\(waitingCount) waiting" : status.label)
    }
}

enum StatusIcon {
    static func image(status: SessionStatus, waitingCount: Int) -> NSImage {
        let showsCount = waitingCount > 0
        let size = NSSize(width: showsCount ? 28 : 16, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            let color = nsColor(status)
            color.setFill()
            let dot = NSRect(x: 1, y: (rect.height - 8) / 2, width: 8, height: 8)
            NSBezierPath(ovalIn: dot).fill()
            if showsCount {
                let text = "\(waitingCount)" as NSString
                let attributes: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
                    .foregroundColor: NSColor.labelColor,
                ]
                let textSize = text.size(withAttributes: attributes)
                text.draw(
                    at: NSPoint(x: 12, y: (rect.height - textSize.height) / 2),
                    withAttributes: attributes
                )
            }
            return true
        }
        image.isTemplate = false
        return image
    }

    private static func nsColor(_ status: SessionStatus) -> NSColor {
        switch status {
        case .working: .systemBlue
        case .waiting: .systemOrange
        case .done: .systemGreen
        case .error: .systemRed
        }
    }
}

struct MenuBarPanel: View {
    @Bindable var store: SessionStore
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    StatusCountPill(status: .waiting, text: "\(store.counts.waiting) waiting")
                    StatusCountPill(status: .working, text: "\(store.counts.working) working")
                    StatusCountPill(status: .done, text: "\(store.counts.done) done")
                    StatusCountPill(status: .error, text: "\(store.counts.error) error")
                }
            }
            .padding(.bottom, 6)
            Divider()
            section("Needs you", sessions: store.sessions.filter { $0.status == .waiting })
            section("Running", sessions: store.sessions.filter { $0.status == .working })
            section("Finished", sessions: store.sessions.filter { $0.status == .done || $0.status == .error })
            if store.sessions.isEmpty {
                Text("No sessions yet")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 12)
            }
            Divider()
            commandRow("Open AgentDock", shortcut: "⌘O") {
                openWindow(id: "main")
                WindowActivator.focusMain()
                dismiss()
            }
            commandRow("New session…", shortcut: "⌘N") {
                store.isPresentingNewSession = true
                openWindow(id: "main")
                WindowActivator.focusMain()
                dismiss()
            }
            commandRow(store.notificationsArePaused ? "Resume notifications" : "Pause notifications for 1 hour", shortcut: "") {
                if store.notificationsArePaused {
                    store.resumeNotifications()
                } else {
                    store.pauseNotificationsForOneHour()
                }
            }
            commandRow("Quit AgentDock", shortcut: "⌘Q") {
                NSApp.terminate(nil)
            }
        }
        .padding(12)
        .frame(width: 440)
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private func section(_ title: String, sessions: [LiveSession]) -> some View {
        if !sessions.isEmpty {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.top, 8)
            ForEach(sessions) { session in
                menuRow(session)
            }
        }
    }

    private func menuRow(_ session: LiveSession) -> some View {
        HStack(spacing: 10) {
            Button {
                jump(session.id)
            } label: {
                HStack(spacing: 10) {
                    StatusDot(status: session.status, diameter: 8, breathes: session.status == .waiting)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(session.name)
                            .font(.body.weight(.semibold))
                            .lineLimit(1)
                        Text(StatusText.menuDetail(
                            agent: session.agentName,
                            project: session.projectName,
                            status: session.status,
                            elapsed: store.now.timeIntervalSince(session.statusSince),
                            exitCode: session.exitCode
                        ))
                        .font(.subheadline)
                        .foregroundStyle(session.status == .waiting ? Color.orange : Color.secondary)
                        .lineLimit(1)
                    }
                }
            }
            .buttonStyle(.plain)
            Spacer(minLength: 8)
            if session.status == .waiting {
                Button("Approve") { store.sendKey(.return, to: session.id) }
                    .buttonStyle(.plain)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.onAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.orange))
                Button("Jump to") { jump(session.id) }
                    .buttonStyle(.plain)
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.field))
            } else if let number = store.shortcutNumber(for: session.id) {
                Text("⌘\(number)")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(session.status == .waiting ? Color.orange.opacity(0.16) : Color.clear)
        )
    }

    private func commandRow(_ title: String, shortcut: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .font(.body)
                    .foregroundStyle(.primary)
                Spacer()
                if !shortcut.isEmpty {
                    Text(shortcut)
                        .font(.body)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 36)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func jump(_ id: UUID) {
        store.jump(to: id)
        dismiss()
    }
}

#if DEBUG
#Preview("Menu bar") {
    MenuBarPanel(store: PreviewSamples.store())
        .preferredColorScheme(.dark)
}
#endif
