import XCTest
import AgentDockCore

final class SupportTests: XCTestCase {
    func testStatusCopyMatchesTheFrames() {
        XCTAssertEqual(StatusText.compactDuration(72), "1 m")
        XCTAssertEqual(StatusText.preciseDuration(72), "1 m 12 s")
        XCTAssertEqual(StatusText.compactDuration(4 * 60), "4 m")
        XCTAssertEqual(StatusText.compactDuration(11 * 60), "11 m")
        XCTAssertEqual(
            StatusText.sidebarDetail(agent: "Claude Code", status: .waiting, elapsed: 72, exitCode: nil),
            "Claude Code · Waiting 1 m"
        )
        XCTAssertEqual(
            StatusText.sidebarDetail(agent: "Codex", status: .working, elapsed: 4 * 60, exitCode: nil),
            "Codex · Working 4 m"
        )
        XCTAssertEqual(
            StatusText.sidebarDetail(agent: "Gemini CLI", status: .done, elapsed: 6 * 60, exitCode: 0),
            "Gemini CLI · Done 6 m ago"
        )
        XCTAssertEqual(
            StatusText.sidebarDetail(agent: "Claude Code", status: .error, elapsed: 30, exitCode: 1),
            "Claude Code · Exit code 1"
        )
        XCTAssertEqual(
            StatusText.menuDetail(agent: "Claude Code", project: "docs-site", status: .error, elapsed: 30, exitCode: 1),
            "Claude Code · docs-site · exit code 1"
        )
        XCTAssertEqual(StatusText.waitingHeadline(elapsed: 72), "Waiting for you · 1 m 12 s")
        XCTAssertEqual(StatusText.sidebarDetail(agent: "Claude Code", status: .error, elapsed: 1, exitCode: nil), "Claude Code · Stopped")
    }

    func testProjectNameAndHomeAbbreviation() {
        XCTAssertEqual(ProjectName.from(folderPath: "/Users/me/code/api-gateway"), "api-gateway")
        XCTAssertEqual(PathDisplay.abbreviate("/Users/me/code/api-gateway", home: "/Users/me"), "~/code/api-gateway")
        XCTAssertEqual(PathDisplay.abbreviate("/Users/me", home: "/Users/me"), "~")
        XCTAssertEqual(PathDisplay.abbreviate("/other", home: "/Users/me"), "/other")
    }

    func testAgentLocator() {
        let files: Set<String> = [
            "/usr/local/bin/claude",
            "/opt/homebrew/bin/agent",
            "/opt/homebrew/bin/cursor-agent",
        ]
        let resolved = AgentLocator.resolve(
            path: "/usr/bin::/usr/local/bin:/opt/homebrew/bin",
            isExecutable: { files.contains($0) }
        )
        XCTAssertEqual(resolved.map(\.definition.id), ["claude", "codex", "cursor", "gemini"])
        XCTAssertEqual(resolved[0].executablePath, "/usr/local/bin/claude")
        XCTAssertEqual(resolved[0].statusLine, "Ready on this Mac")
        XCTAssertNil(resolved[1].executablePath)
        XCTAssertEqual(resolved[1].statusLine, "Not found on your PATH")
        XCTAssertEqual(resolved[2].executablePath, "/opt/homebrew/bin/agent")
        XCTAssertNil(resolved[3].executablePath)
    }

    func testLaunchPathFillsFinderGaps() {
        let merged = LaunchEnvironment.mergedPath(existing: "/usr/bin:/usr/bin", home: "/Users/me")
        XCTAssertEqual(
            merged,
            "/usr/bin:/opt/homebrew/bin:/usr/local/bin:/bin:/usr/sbin:/sbin:/Users/me/.local/bin"
        )
        let variables = LaunchEnvironment.variables(parent: ["TERM": "dumb", "FOO": "bar"], home: "/Users/me")
        XCTAssertTrue(variables.contains("TERM=xterm-256color"))
        XCTAssertTrue(variables.contains("FOO=bar"))
        XCTAssertTrue(variables.contains("HOME=/Users/me"))
        XCTAssertTrue(variables.contains("LANG=en_US.UTF-8"))
        XCTAssertEqual(variables, variables.sorted())
    }

    func testWorktreePlan() {
        let id = UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!
        let plan = WorktreePlan.make(
            sourceDirectory: "/repo",
            storageRoot: "/tmp/worktrees",
            sessionName: "Fix flaky retry test",
            sessionID: id
        )
        XCTAssertEqual(plan.branch, "agentdock/fix-flaky-retry-test-aaaaaaaa")
        XCTAssertEqual(plan.worktreePath, "/tmp/worktrees/aaaaaaaa")
        XCTAssertEqual(plan.gitArguments, ["-C", "/repo", "worktree", "add", "-b", plan.branch, plan.worktreePath])
        XCTAssertEqual(WorktreePlan.slugify("  "), "session")
        XCTAssertEqual(WorktreePlan.slugify("Hello, world!"), "hello-world")
        XCTAssertEqual(WorktreePlan.slugify(String(repeating: "a", count: 80)).count, 40)
    }

    func testNotificationGate() {
        let now = Date(timeIntervalSince1970: 50)
        XCTAssertTrue(NotificationGate.shouldNotify(previous: .working, next: .waiting, pausedUntil: nil, now: now))
        XCTAssertFalse(NotificationGate.shouldNotify(previous: .waiting, next: .waiting, pausedUntil: nil, now: now))
        XCTAssertFalse(NotificationGate.shouldNotify(previous: .working, next: .done, pausedUntil: nil, now: now))
        XCTAssertFalse(NotificationGate.shouldNotify(
            previous: .working,
            next: .waiting,
            pausedUntil: now.addingTimeInterval(10),
            now: now
        ))
        XCTAssertTrue(NotificationGate.shouldNotify(
            previous: .working,
            next: .waiting,
            pausedUntil: now.addingTimeInterval(-1),
            now: now
        ))
    }

    func testSessionRecordRoundTrip() throws {
        let record = SessionRecord(
            id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!,
            name: "Retry test fix",
            agentID: "claude",
            executablePath: "/usr/local/bin/claude",
            folderPath: "/Users/me/code/api-gateway",
            workingDirectory: "/tmp/worktrees/aaaaaaaa",
            usesWorktree: true,
            createdAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        XCTAssertEqual(record.projectName, "api-gateway")
        XCTAssertEqual(record.agentName, "Claude Code")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let data = try encoder.encode(record)
        let decoded = try decoder.decode(SessionRecord.self, from: data)
        XCTAssertEqual(decoded, record)
    }
}
