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
}
