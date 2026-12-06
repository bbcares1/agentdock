import SwiftUI
import AgentDockCore

/// Sizes shared by `QuickNavView` and the panel that hosts it.
enum QuickNavLayout {
    static let width: CGFloat = 440
    static let cornerRadius: CGFloat = 12
    static let headerHeight: CGFloat = 40
    static let footerHeight: CGFloat = 28
    static let rowHeight: CGFloat = 44
    static let listPadding: CGFloat = 6
    static let emptyHeight: CGFloat = 72
    /// More sessions than this scroll.
    static let maxVisibleRows = 8

    static func listHeight(rowCount: Int) -> CGFloat {
        guard rowCount > 0 else { return emptyHeight }
        return CGFloat(min(rowCount, maxVisibleRows)) * rowHeight + listPadding * 2
    }

    /// Header + divider + list + divider + footer.
    static func size(rowCount: Int) -> CGSize {
        CGSize(width: width, height: headerHeight + 1 + listHeight(rowCount: rowCount) + 1 + footerHeight)
    }
}

/// ⌘J: every session in tab order with its status dot, agent and ⌘1–⌘9 shortcut.
/// Styled like the menu bar dropdown.
@MainActor
struct QuickNavView: View {
    let model: AppModel
    let state: QuickNavState
    let onOpen: (UUID) -> Void
    let onCountChange: (Int) -> Void

    var body: some View {
        let entries = model.quickNavEntries
        VStack(spacing: 0) {
            header
                .frame(height: QuickNavLayout.headerHeight)
            Divider()
            Group {
                if entries.isEmpty {
                    Text("No sessions yet. Press ⌘N to start one.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    list(entries)
                }
            }
            .frame(height: QuickNavLayout.listHeight(rowCount: entries.count))
            Divider()
            footer
                .frame(height: QuickNavLayout.footerHeight)
        }
        .frame(width: QuickNavLayout.width, height: QuickNavLayout.size(rowCount: entries.count).height)
        .onChange(of: entries.count) { _, newCount in
            onCountChange(newCount)
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "rectangle.stack")
                .foregroundStyle(.secondary)
            Text("Go to Session")
                .font(.headline)
            Spacer()
            let waiting = model.summary.count(.waiting)
            if waiting > 0 {
                CountChip(status: .waiting, count: waiting, label: "waiting")
            }
            Text("⌘J")
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
    }

    private func list(_ entries: [QuickNavEntry<SessionController>]) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(entries, id: \.item.id) { entry in
                        QuickNavRow(
                            session: entry.item,
                            shortcut: entry.shortcutLabel,
                            isHighlighted: state.highlightedIndex == entry.index,
                            onHighlight: { state.highlightedIndex = entry.index },
                            onOpen: { onOpen(entry.item.id) }
                        )
                        .id(entry.index)
                    }
                }
                .padding(.vertical, QuickNavLayout.listPadding)
            }
            .onChange(of: state.highlightedIndex) { _, index in
                if let index {
                    proxy.scrollTo(index)
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 14) {
            Text("↑↓ move")
            Text("⏎ open")
            Text("⌘1–⌘9 jump")
            Text("⎋ close")
            Spacer()
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14)
    }
}

@MainActor
struct QuickNavRow: View {
    let session: SessionController
    let shortcut: String?
    let isHighlighted: Bool
    let onHighlight: () -> Void
    let onOpen: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            StatusDot(status: session.status, size: 8)
            VStack(alignment: .leading, spacing: 1) {
                Text(session.name)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                Text("\(session.agent.displayName) · \(session.status.displayName) · \(session.project)")
                    .font(.caption)
                    .foregroundStyle(isHighlighted ? AnyShapeStyle(Color.white.opacity(0.85)) : detailStyle)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            if let shortcut {
                Text(shortcut)
                    .font(.callout)
                    .monospacedDigit()
                    .foregroundStyle(isHighlighted ? AnyShapeStyle(Color.white.opacity(0.85)) : AnyShapeStyle(.secondary))
            }
        }
        .foregroundStyle(isHighlighted ? AnyShapeStyle(Color.white) : AnyShapeStyle(.primary))
        .padding(.horizontal, 8)
        .frame(height: QuickNavLayout.rowHeight)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(isHighlighted ? Color.accentColor.opacity(0.85) : Color.clear)
        )
        .padding(.horizontal, 6)
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpen)
        .onHover { inside in
            if inside {
                onHighlight()
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(Text(accessibilityHintText))
    }

    private var accessibilityHintText: String {
        guard let shortcut else { return "Opens the session" }
        return "Opens the session. Shortcut: \(shortcut)"
    }

    private var detailStyle: AnyShapeStyle {
        session.status == .waiting ? AnyShapeStyle(Color.orange) : AnyShapeStyle(.secondary)
    }
}

#if DEBUG
#Preview("Quick navigation") {
    QuickNavView(model: PreviewData.model(), state: QuickNavState(), onOpen: { _ in }, onCountChange: { _ in })
}
#endif
