import SwiftUI
import AppKit
import Observation
import AgentDockCore

/// The keyboard highlight in the quick-navigation list, shared by the controller (arrow keys)
/// and the SwiftUI rows (hover, drawing).
@MainActor
@Observable
final class QuickNavState {
    var highlightedIndex: Int?
}

/// Owns the ⌘J quick-navigation panel: a floating, borderless panel listing every session.
///
/// Keys (↑ ↓ ⏎ ⎋ ⌘J ⌘1–⌘9) reach it through `KeyboardShortcutMonitor`. The panel closes when
/// it loses key status (click elsewhere, app switch), on Escape, and after a pick.
@MainActor
final class QuickNavController {
    static let shared = QuickNavController(model: .shared)

    let model: AppModel
    let state: QuickNavState
    private var panel: QuickNavPanel?
    private var resignObserver: NSObjectProtocol?

    init(model: AppModel) {
        self.model = model
        self.state = QuickNavState()
    }

    var isVisible: Bool { panel?.isVisible ?? false }

    func isPanel(_ window: NSWindow?) -> Bool {
        guard let window, let panel else { return false }
        return window === panel
    }

    func toggle() {
        if isVisible {
            close()
        } else {
            show()
        }
    }

    func show() {
        guard model.isMainUIActive, !model.isShowingNewSession else {
            NSSound.beep()
            return
        }
        let panel = self.panel ?? makePanel()
        let count = model.sessions.count
        let selected = model.selectedSessionID.flatMap { id in model.sessions.firstIndex { $0.id == id } }
        state.highlightedIndex = QuickNavSelection.initialIndex(selectedIndex: selected, count: count)
        resize(panel, rowCount: count)
        position(panel)
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.invalidateShadow()
    }

    func close() {
        guard let panel, panel.isVisible else { return }
        panel.orderOut(nil)
    }

    func moveHighlight(by delta: Int) {
        state.highlightedIndex = QuickNavSelection.moved(from: state.highlightedIndex, by: delta, count: model.sessions.count)
    }

    func openHighlighted() {
        guard let index = QuickNavSelection.clamped(state.highlightedIndex, count: model.sessions.count) else {
            close()
            return
        }
        openSession(model.sessions[index].id)
    }

    /// Closes the panel and focuses the session in the main window.
    func openSession(_ sessionID: UUID) {
        close()
        model.jump(to: sessionID)
    }

    /// Keeps the panel's height in step with the list while it is open.
    func sessionCountChanged(_ count: Int) {
        state.highlightedIndex = QuickNavSelection.clamped(state.highlightedIndex, count: count)
        guard let panel, panel.isVisible else { return }
        let top = panel.frame.maxY
        resize(panel, rowCount: count)
        panel.setFrameTopLeftPoint(NSPoint(x: panel.frame.minX, y: top))
        panel.invalidateShadow()
    }

    // MARK: Panel

    private func makePanel() -> QuickNavPanel {
        let panel = QuickNavPanel(
            contentRect: NSRect(origin: .zero, size: QuickNavLayout.size(rowCount: 0)),
            styleMask: [.borderless],
            backing: .buffered,
            defer: true
        )
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.animationBehavior = .utilityWindow
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]

        // Menu-like translucent background with rounded corners, like the menu bar dropdown.
        let background = NSVisualEffectView()
        background.material = .menu
        background.blendingMode = .behindWindow
        background.state = .active
        background.maskImage = Self.roundedMask(radius: QuickNavLayout.cornerRadius)

        let hosting = NSHostingView(rootView: QuickNavView(
            model: model,
            state: state,
            onOpen: { [weak self] id in self?.openSession(id) },
            onCountChange: { [weak self] count in self?.sessionCountChanged(count) }
        ))
        // The controller sizes the panel (`QuickNavLayout`); the hosting view just fills it.
        hosting.sizingOptions = []
        hosting.translatesAutoresizingMaskIntoConstraints = false
        background.addSubview(hosting)
        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: background.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: background.trailingAnchor),
            hosting.topAnchor.constraint(equalTo: background.topAnchor),
            hosting.bottomAnchor.constraint(equalTo: background.bottomAnchor)
        ])
        panel.contentView = background

        resignObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification,
            object: panel,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.close()
            }
        }
        self.panel = panel
        return panel
    }

    /// A stretchable rounded-rectangle mask: rounds the blur and, through the window's alpha,
    /// the panel's shadow.
    private static func roundedMask(radius: CGFloat) -> NSImage {
        let edge = radius * 2 + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }

    private func resize(_ panel: NSPanel, rowCount: Int) {
        panel.setContentSize(QuickNavLayout.size(rowCount: rowCount))
    }

    /// Centered horizontally over the main window, in its upper part; or centered on screen.
    private func position(_ panel: NSPanel) {
        let size = panel.frame.size
        if let window = model.mainWindow, window.isVisible, !window.isMiniaturized {
            let frame = window.frame
            let x = frame.midX - size.width / 2
            let top = frame.maxY - min(120, frame.height * 0.2)
            panel.setFrameTopLeftPoint(NSPoint(x: x, y: top))
        } else if let screen = NSScreen.main {
            let visible = screen.visibleFrame
            let x = visible.midX - size.width / 2
            let top = visible.maxY - visible.height * 0.2
            panel.setFrameTopLeftPoint(NSPoint(x: x, y: top))
        } else {
            panel.center()
        }
    }
}

/// A borderless panel that can still become key, so it receives the arrow keys.
final class QuickNavPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
