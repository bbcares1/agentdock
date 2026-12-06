import SwiftUI
import AppKit

/// Shows a session's long-lived `AgentTerminalView` inside SwiftUI.
///
/// The representable only owns a plain container view; the terminal view itself belongs to
/// `SessionController` and is moved into the container when the selection changes. SwiftUI
/// can rebuild this representable as often as it likes without touching the process.
/// (No `dismantleNSView`: a discarded container simply drops the subview, and `show(_:)`
/// re-parents the terminal into the next container.)
@MainActor
struct TerminalHostView: NSViewRepresentable {
    let session: SessionController

    func makeNSView(context: Context) -> TerminalContainerView {
        let container = TerminalContainerView()
        container.show(session.terminalView)
        return container
    }

    func updateNSView(_ container: TerminalContainerView, context: Context) {
        container.show(session.terminalView)
    }
}

final class TerminalContainerView: NSView {
    private(set) weak var hostedView: NSView?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
    }

    func show(_ view: NSView) {
        guard hostedView !== view || view.superview !== self else { return }
        if let old = hostedView, old.superview === self {
            old.removeFromSuperview()
        }
        view.removeFromSuperview()
        view.frame = bounds
        view.autoresizingMask = [.width, .height]
        addSubview(view)
        hostedView = view
        focusHostedView()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        focusHostedView()
    }

    /// Give keyboard focus to the terminal so the user can type immediately after switching tabs.
    private func focusHostedView() {
        Task { @MainActor [weak self] in
            guard let self, let view = self.hostedView, let window = self.window else { return }
            window.makeFirstResponder(view)
        }
    }
}
