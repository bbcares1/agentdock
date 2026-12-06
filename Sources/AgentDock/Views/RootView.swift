import SwiftUI
import AppKit
import AgentDockCore

/// The main window's content: welcome -> permission check -> sessions UI.
@MainActor
struct RootView: View {
    let model: AppModel

    var body: some View {
        Group {
            switch model.onboarding.step {
            case .welcome:
                WelcomeView {
                    model.onboarding.continueFromWelcome()
                }
            case .permissions:
                PermissionsView(permissions: model.permissions, onboarding: model.onboarding)
            case .main:
                MainWindowView(model: model)
            }
        }
        .background(
            WindowReader { window in
                if let window {
                    model.mainWindow = window
                }
            }
        )
    }
}

/// Reports the `NSWindow` hosting a SwiftUI view, so AppKit code (the keyboard monitor, the
/// quick-navigation panel) can tell the main window apart from sheets and panels.
@MainActor
struct WindowReader: NSViewRepresentable {
    let onWindow: (NSWindow?) -> Void

    func makeNSView(context: Context) -> WindowReaderView {
        let view = WindowReaderView()
        view.onWindow = onWindow
        return view
    }

    func updateNSView(_ view: WindowReaderView, context: Context) {
        view.onWindow = onWindow
    }
}

final class WindowReaderView: NSView {
    var onWindow: ((NSWindow?) -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        onWindow?(window)
    }
}
