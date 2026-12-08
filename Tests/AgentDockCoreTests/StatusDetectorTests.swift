import XCTest
import AgentDockCore

final class StatusDetectorTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)
    private let detector = StatusDetector(waitingIdleThreshold: 2.5)

    func testIdlePromptBecomesWaiting() {
        let verdict = detector.evaluate(observation(
            output: "go test ./... -race -count=50\nRun this command?\n",
            idle: 2.5,
            process: .running
        ))
        XCTAssertEqual(verdict.status, .waiting)
        XCTAssertEqual(verdict.reading.question, "Run this command?")
        XCTAssertEqual(verdict.reading.command, "go test ./... -race -count=50")
    }

    func testPromptThatJustArrivedStaysWorking() {
        let verdict = detector.evaluate(observation(
            output: "$ ",
            idle: 2.49,
            process: .running
        ))
        XCTAssertEqual(verdict.status, .working)
        XCTAssertTrue(verdict.reading.isPrompt)
        XCTAssertNil(verdict.reading.question)
    }

    func testLongIdleWithoutPromptStaysWorking() {
        let verdict = detector.evaluate(observation(
            output: "Still compiling the package\n",
            idle: 30,
            process: .running
        ))
        XCTAssertEqual(verdict.status, .working)
        XCTAssertFalse(verdict.reading.isPrompt)
    }

    func testFreshProcessWithNoOutputIsWorking() {
        let verdict = detector.evaluate(StatusObservation(
            output: "",
            lastOutputAt: nil,
            now: now,
            process: .running
        ))
        XCTAssertEqual(verdict.status, .working)
    }

    func testCleanExitIsDoneAndFailureIsError() {
        let done = detector.evaluate(observation(output: "ok\n", idle: 10, process: .exited(code: 0)))
        XCTAssertEqual(done.status, .done)
        XCTAssertEqual(done.exitCode, 0)

        let failed = detector.evaluate(observation(output: "boom\n", idle: 1, process: .exited(code: 1)))
        XCTAssertEqual(failed.status, .error)
        XCTAssertEqual(failed.exitCode, 1)

        let signal = detector.evaluate(observation(output: "", idle: nil, process: .exited(code: nil)))
        XCTAssertEqual(signal.status, .error)
        XCTAssertNil(signal.exitCode)
    }

    func testNotStartedIsDone() {
        let verdict = detector.evaluate(observation(output: "", idle: nil, process: .notStarted))
        XCTAssertEqual(verdict.status, .done)
    }

    func testMockProseIsNotAPromptUntilTheQuestion() {
        let prose = """
        ~/code/api-gateway on main
        > Fix the flaky TestRetryBackoff. It fails about 1 run in 20.
        The test sleeps a fixed 50 ms and races the timer in Backoff.
        Plan: inject a fake clock, drop the sleep, add a jitter test.
        ok gateway/retry 0.412s
        Now I want to run the full suite with the race detector.
        """
        let working = detector.evaluate(observation(output: prose, idle: 20, process: .running))
        XCTAssertEqual(working.status, .working)

        let asked = prose + "\ngo test ./... -race -count=50\nRun this command?\n"
        let waiting = detector.evaluate(observation(output: asked, idle: 72, process: .running))
        XCTAssertEqual(waiting.status, .waiting)
        XCTAssertEqual(waiting.reading.question, "Run this command?")
        XCTAssertEqual(waiting.reading.command, "go test ./... -race -count=50")
    }

    func testPromptShapes() {
        XCTAssertTrue(PromptMatcher.isPromptLike("$"))
        XCTAssertTrue(PromptMatcher.isPromptLike("user@host:~/code %"))
        XCTAssertTrue(PromptMatcher.isPromptLike("Proceed? [Y/n]"))
        XCTAssertTrue(PromptMatcher.isPromptLike("Press Enter to continue"))
        XCTAssertTrue(PromptMatcher.isPromptLike("❯"))
        XCTAssertFalse(PromptMatcher.isPromptLike("> Fix the flaky TestRetryBackoff. It fails about 1 run in 20."))
        XCTAssertFalse(PromptMatcher.isPromptLike("Now I want to run the full suite with the race detector."))
        XCTAssertFalse(PromptMatcher.isPromptLike("ok gateway/retry 0.412s"))
        XCTAssertFalse(PromptMatcher.isPromptLike(""))
    }

    func testColoredPromptIsStillAPrompt() {
        let line = TerminalText.lastNonEmptyLine(from: "\u{1B}[32m$\u{1B}[0m")
        XCTAssertEqual(line, "$")
        XCTAssertTrue(PromptMatcher.isPromptLike(line))
    }

    func testMostUrgentAndCounts() {
        XCTAssertEqual(SessionStatus.mostUrgent([SessionStatus.done, .working, .waiting]), .waiting)
        XCTAssertEqual(SessionStatus.mostUrgent([.waiting, .error, .working]), .error)
        XCTAssertEqual(SessionStatus.mostUrgent([SessionStatus]()), .done)
        let counts = StatusCounts([SessionStatus.working, .working, .waiting, .done, .error])
        XCTAssertEqual(counts, StatusCounts(working: 2, waiting: 1, done: 1, error: 1))
    }

    private func observation(output: String, idle: TimeInterval?, process: ProcessLiveness) -> StatusObservation {
        StatusObservation(
            output: output,
            lastOutputAt: idle.map { now.addingTimeInterval(-$0) },
            now: now,
            process: process
        )
    }
}
