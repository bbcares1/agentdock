import AppKit
import UserNotifications
import XCTest
@testable import AgentDock

final class SecurityBoundaryTests: XCTestCase {
    @MainActor
    func testTerminalOutputCannotReadClipboard() async throws {
        let view = AgentTerminalView(frame: NSRect(x: 0, y: 0, width: 800, height: 500))
        let delegate = try XCTUnwrap(view.terminalDelegate)
        guard delegate !== view else {
            XCTFail("The local process delegate can access the system clipboard.")
            return
        }

        XCTAssertNil(view.clipboardRead(source: view.getTerminal()))
    }

    @MainActor
    func testTerminalStillForwardsUserInput() async {
        let view = AgentTerminalView(frame: NSRect(x: 0, y: 0, width: 800, height: 500))
        var inputEvents = 0
        view.onUserInput = { inputEvents += 1 }

        view.insertText("test", replacementRange: NSRange(location: 0, length: 0))

        XCTAssertEqual(inputEvents, 1)
    }

    @MainActor
    func testOnlyOpenActionsNavigateToSession() async {
        let service = NotificationService()
        let sessionID = UUID()
        var openedSessions: [UUID] = []
        service.onOpenSession = { openedSessions.append($0) }

        for identifier in ["agentdock.approve", "agentdock.deny", UNNotificationDismissActionIdentifier, "unknown"] {
            service.handle(sessionIDString: sessionID.uuidString, actionIdentifier: identifier)
        }
        service.handle(sessionIDString: "invalid", actionIdentifier: UNNotificationDefaultActionIdentifier)
        XCTAssertTrue(openedSessions.isEmpty)

        service.handle(sessionIDString: sessionID.uuidString, actionIdentifier: UNNotificationDefaultActionIdentifier)
        service.handle(sessionIDString: sessionID.uuidString, actionIdentifier: "agentdock.open")
        XCTAssertEqual(openedSessions, [sessionID, sessionID])
    }
}
