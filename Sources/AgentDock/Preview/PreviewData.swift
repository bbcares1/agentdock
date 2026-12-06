#if DEBUG
import Foundation
import AgentDockCore

/// PREVIEW-ONLY illustrative sessions for SwiftUI `#Preview`s.
///
/// Compiled only in DEBUG and never referenced by the running app: the shipped app starts
/// empty and only shows sessions the user creates. These sessions have no process.
@MainActor
enum PreviewData {
    static func model() -> AppModel {
        let model = AppModel(live: false)
        model.loadPreviewSessions(sessions())
        return model
    }

    static func waitingSession() -> SessionController {
        SessionController(
            previewName: "Retry test fix",
            agent: .claudeCode,
            folder: URL(fileURLWithPath: "/Users/preview/code/api-gateway"),
            status: .waiting,
            since: 72,
            waitingReason: "Do you want to proceed?"
        )
    }

    static func sessions() -> [SessionController] {
        [
            waitingSession(),
            SessionController(previewName: "Rate limiter", agent: .codex,
                              folder: URL(fileURLWithPath: "/Users/preview/code/api-gateway"),
                              status: .working, since: 240),
            SessionController(previewName: "SwiftData migration", agent: .cursorCLI,
                              folder: URL(fileURLWithPath: "/Users/preview/code/ios-notes"),
                              status: .working, since: 660),
            SessionController(previewName: "Unit tests for sync", agent: .geminiCLI,
                              folder: URL(fileURLWithPath: "/Users/preview/code/ios-notes"),
                              status: .done, since: 360, exitStatus: .exited(code: 0)),
            SessionController(previewName: "Link sweep", agent: .claudeCode,
                              folder: URL(fileURLWithPath: "/Users/preview/code/docs-site"),
                              status: .error, since: 900, exitStatus: .exited(code: 1))
        ]
    }
}
#endif
