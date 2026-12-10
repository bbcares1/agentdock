import XCTest
@testable import AgentDock

final class AppUpdateTests: XCTestCase {
    func testOnlyNewerVersionsAreUpdates() throws {
        let latest = try release(tag: "v0.3.10")

        XCTAssertTrue(latest.isNewer(than: "0.3.2"))
        XCTAssertFalse(latest.isNewer(than: "0.3.10"))
        XCTAssertFalse(latest.isNewer(than: "0.4.0"))
        XCTAssertEqual(latest.version, "0.3.10")
        XCTAssertEqual(latest.url.absoluteString, "https://github.com/bbcares1/agentdock/releases/tag/v0.3.10")
    }

    func testDraftsPrereleasesAndInvalidTagsAreIgnored() throws {
        XCTAssertFalse(try release(tag: "v0.4.0", draft: true).isNewer(than: "0.3.2"))
        XCTAssertFalse(try release(tag: "v0.4.0", prerelease: true).isNewer(than: "0.3.2"))
        XCTAssertFalse(try release(tag: "v0.4.0-beta.1").isNewer(than: "0.3.2"))
        XCTAssertFalse(try release(tag: "v0..4").isNewer(than: "0.3.2"))
    }

    private func release(tag: String, draft: Bool = false, prerelease: Bool = false) throws -> AgentDockRelease {
        let json = """
        {"tag_name": "\(tag)", "draft": \(draft), "prerelease": \(prerelease)}
        """
        return try JSONDecoder().decode(AgentDockRelease.self, from: Data(json.utf8))
    }
}
