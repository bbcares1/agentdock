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
        .safeAreaInset(edge: .top, spacing: 0) {
            if let release = model.updates.availableRelease, !model.updates.isReminderDismissed {
                HStack(spacing: 12) {
                    Label("AgentDock \(release.version) is available.", systemImage: "arrow.down.circle")
                    Spacer()
                    Link("View Release", destination: release.url)
                    Button {
                        model.updates.dismissReminder()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Dismiss update reminder")
                    .help("Dismiss update reminder")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .background(.bar)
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
