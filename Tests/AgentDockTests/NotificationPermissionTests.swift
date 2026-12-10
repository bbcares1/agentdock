import AppKit
import XCTest
import UserNotifications
@testable import AgentDock

final class NotificationPermissionTests: XCTestCase {
    @MainActor
    func testAuthorizationDeterminesPermissionLabel() async {
        XCTAssertEqual(PermissionCenter.state(for: .notDetermined), .notDetermined)
        XCTAssertEqual(PermissionCenter.state(for: .denied), .denied)
        XCTAssertEqual(PermissionCenter.state(for: .provisional), .limited)
        let authorized = PermissionCenter.state(for: .authorized)
        XCTAssertEqual(authorized, .granted)
        XCTAssertEqual(authorized.displayName, "Enabled")
    }

    @MainActor
    func testKeyWindowOnAnotherSpaceDoesNotSuppressNotifications() async {
        _ = NSApplication.shared
        let model = AppModel(live: false)
        let window = TestSpaceWindow(
            contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: true
        )
        model.mainWindow = window

        XCTAssertTrue(model.isMainWindowInFront(keyWindow: window))

        window.testIsOnActiveSpace = false

        XCTAssertFalse(model.isMainWindowInFront(keyWindow: window))
    }
}

private final class TestSpaceWindow: NSWindow {
    var testIsOnActiveSpace = true
    override var isVisible: Bool { true }
    override var isOnActiveSpace: Bool { testIsOnActiveSpace }
}
