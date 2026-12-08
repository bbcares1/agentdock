import AgentDockCore
import Foundation

#if DEBUG
enum PreviewSamples {
    static let now = Date(timeIntervalSince1970: 1_764_000_000)

    static let heroOutput = """
    ~/code/api-gateway on main
    > Fix the flaky TestRetryBackoff. It fails about 1 run in 20.
    The test sleeps a fixed 50 ms and races the timer in Backoff.
    Plan: inject a fake clock, drop the sleep, add a jitter test.
    ok gateway/retry 0.412s
    Now I want to run the full suite with the race detector.
    go test ./... -race -count=50
    Run this command?
    """

    static let agents: [ResolvedAgent] = [
        ResolvedAgent(definition: AgentCatalog.known[0], executablePath: "/opt/homebrew/bin/claude"),
        ResolvedAgent(definition: AgentCatalog.known[1], executablePath: "/opt/homebrew/bin/codex"),
        ResolvedAgent(definition: AgentCatalog.known[2], executablePath: "/usr/local/bin/agent"),
        ResolvedAgent(definition: AgentCatalog.known[3], executablePath: nil),
    ]

    @MainActor
    static func store() -> SessionStore {
        let waiting = make(
            name: "Retry test fix",
            agentID: "claude",
            executable: "/opt/homebrew/bin/claude",
            folder: "/Users/me/code/api-gateway",
            status: .waiting,
            elapsed: 72,
            output: heroOutput,
            process: .running
        )
        let verdict = StatusDetector().evaluate(StatusObservation(
            output: heroOutput,
            lastOutputAt: now.addingTimeInterval(-72),
            now: now,
            process: .running
        ))
        waiting.status = verdict.status
        waiting.reading = verdict.reading
        waiting.lastOutputAt = now.addingTimeInterval(-72)

        let sessions = [
            waiting,
            make(
                name: "Rate limiter",
                agentID: "codex",
                executable: "/opt/homebrew/bin/codex",
                folder: "/Users/me/code/api-gateway",
                status: .working,
                elapsed: 4 * 60,
                output: "running the limiter tests\n",
                process: .running
            ),
            make(
                name: "SwiftData migration",
                agentID: "cursor",
                executable: "/usr/local/bin/agent",
                folder: "/Users/me/code/ios-notes",
                status: .working,
                elapsed: 11 * 60,
                output: "migrating the store\n",
                process: .running
            ),
            make(
                name: "Unit tests for sync",
                agentID: "gemini",
                executable: "/opt/homebrew/bin/gemini",
                folder: "/Users/me/code/ios-notes",
                status: .done,
                elapsed: 6 * 60,
                output: "ok\n",
                process: .exited(code: 0)
            ),
            make(
                name: "Link sweep",
                agentID: "claude",
                executable: "/opt/homebrew/bin/claude",
                folder: "/Users/me/code/docs-site",
                status: .error,
                elapsed: 6 * 60,
                output: "broken link\n",
                process: .exited(code: 1)
            ),
        ]
        return SessionStore(persistence: .memory, seeded: sessions, now: now)
    }

    @MainActor
    private static func make(
        name: String,
        agentID: String,
        executable: String,
        folder: String,
        status: SessionStatus,
        elapsed: TimeInterval,
        output: String,
        process: ProcessLiveness
    ) -> LiveSession {
        let record = SessionRecord(
            id: UUID(),
            name: name,
            agentID: agentID,
            executablePath: executable,
            folderPath: folder,
            workingDirectory: folder,
            usesWorktree: false,
            createdAt: now.addingTimeInterval(-elapsed)
        )
        let session = LiveSession(record: record, start: false, now: now)
        session.status = status
        session.statusSince = now.addingTimeInterval(-elapsed)
        session.output = output
        session.process = process
        session.shouldRun = false
        if case .exited(let code) = process {
            session.exitCode = code
        }
        return session
    }
}
#endif
