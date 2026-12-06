import XCTest
@testable import AgentDockCore

final class StatusDetectorTests: XCTestCase {
    private var clock: ManualTimeSource!
    private var detector: StatusDetector!

    override func setUp() {
        super.setUp()
        clock = ManualTimeSource(Date(timeIntervalSinceReferenceDate: 1_000))
        detector = makeDetector()
    }

    private func makeDetector(
        waiting: TimeInterval = 2,
        idle: TimeInterval = 30,
        extraWaitingRules: [PromptRule] = []
    ) -> StatusDetector {
        StatusDetector(
            configuration: StatusDetectorConfiguration(
                waitingQuietThreshold: waiting,
                idleQuietThreshold: idle,
                waitingRules: PromptRule.defaultWaitingRules + extraWaitingRules
            ),
            clock: clock
        )
    }

    /// Feed text, then let `seconds` of silence pass, then evaluate.
    @discardableResult
    private func feedThenWait(_ text: String, _ seconds: TimeInterval) -> SessionStatus {
        detector.ingest(text: text)
        clock.advance(by: seconds)
        return detector.evaluate()
    }

    // MARK: Basics

    func testStartsWorking() {
        XCTAssertEqual(detector.status, .working)
        XCTAssertEqual(detector.evaluate(), .working)
    }

    func testWorkingWhileOutputIsStreaming() {
        // Even with a prompt-like line on screen, continuous output means working.
        for _ in 0..<20 {
            detector.ingest(text: "Thinking…\r\n> ")
            clock.advance(by: 0.5)
            XCTAssertEqual(detector.evaluate(), .working)
        }
    }

    func testPromptBelowThresholdIsStillWorking() {
        XCTAssertEqual(feedThenWait("Do you want to proceed?\n", 1.9), .working)
    }

    func testPromptAtThresholdIsWaiting() {
        XCTAssertEqual(feedThenWait("Do you want to proceed?\n", 2.0), .waiting)
        XCTAssertEqual(detector.waitingReason, "Do you want to proceed?")
    }

    func testQuietWithoutPromptStaysWorkingUntilIdleThreshold() {
        XCTAssertEqual(feedThenWait("compiling module 3 of 9\n", 5), .working)
        clock.advance(by: 24.9)
        XCTAssertEqual(detector.evaluate(), .working)
        clock.advance(by: 0.1)
        XCTAssertEqual(detector.evaluate(), .idle)
    }

    func testNoOutputAtAllEventuallyIdle() {
        clock.advance(by: 31)
        XCTAssertEqual(detector.evaluate(), .idle)
    }

    // MARK: Prompt-like patterns

    func testClaudeShortcutsHint() {
        let screen = """
        ╭──────────────────────────────────────╮
        │ >                                    │
        ╰──────────────────────────────────────╯
          ? for shortcuts
        """
        XCTAssertEqual(feedThenWait(screen, 3), .waiting)
    }

    func testDoYouWantToProceed() {
        let screen = """
        Bash command
          go test ./... -race -count=50
        Do you want to proceed?
        ❯ 1. Yes
          2. No, and tell Claude what to do differently (esc)
        """
        XCTAssertEqual(feedThenWait(screen, 3), .waiting)
    }

    func testYesNoVariants() {
        for prompt in ["Overwrite file? (y/n)", "Continue [Y/n]", "Delete branch [y/N]", "Proceed (yes/no)"] {
            detector = makeDetector()
            XCTAssertEqual(feedThenWait("\n" + prompt + " ", 3), .waiting, prompt)
        }
    }

    func testHeavyCheckPromptChar() {
        XCTAssertEqual(feedThenWait("Done editing.\n❯ ", 3), .waiting)
    }

    func testGreaterThanPrompt() {
        XCTAssertEqual(feedThenWait("All tests passed.\n> ", 3), .waiting)
    }

    func testBoxedGreaterThanPrompt() {
        XCTAssertEqual(feedThenWait("│ > Try \"fix lint errors\"  │\n", 3), .waiting)
    }

    func testApprove() {
        XCTAssertEqual(feedThenWait("Approve this change to backoff.go\n  1. Yes  2. No\n", 3), .waiting)
    }

    func testAllowCommand() {
        XCTAssertEqual(feedThenWait("Allow command for this session\n", 3), .waiting)
    }

    func testQuestionOnLastLine() {
        XCTAssertEqual(feedThenWait("Run this command?\n", 3), .waiting)
    }

    func testShellStylePromptAtEndOfLastLine() {
        XCTAssertEqual(feedThenWait("me@mac api-gateway % ", 3), .waiting)
    }

    func testPlainOutputIsNotAPrompt() {
        XCTAssertEqual(feedThenWait("ok  gateway/retry  0.412s\nPASS\n", 5), .working)
    }

    func testOldPromptScrolledFarAwayDoesNotCount() {
        var text = "Do you want to proceed?\n"
        for index in 0..<40 {
            text += "log line \(index)\n"
        }
        XCTAssertEqual(feedThenWait(text, 5), .working)
    }

    func testBusyHintVetoesWaiting() {
        let screen = """
        ✻ Pondering… (12s · esc to interrupt)
        > 
        """
        XCTAssertEqual(feedThenWait(screen, 5), .working)
    }

    func testEscToCancelInDialogIsNotBusy() {
        let screen = """
        Do you want to make this edit to backoff.go?
        ❯ 1. Yes
          2. No
        Esc to cancel
        """
        XCTAssertEqual(feedThenWait(screen, 3), .waiting)
    }

    func testCustomRule() {
        let rule = PromptRule(name: "custom", pattern: "READY FOR ORDERS", lineWindow: 2)!
        detector = makeDetector(extraWaitingRules: [rule])
        XCTAssertEqual(feedThenWait("boot ok\nREADY FOR ORDERS\n", 3), .waiting)
    }

    func testInvalidRuleIsRejected() {
        XCTAssertNil(PromptRule(name: "bad", pattern: "([unclosed", lineWindow: 1))
    }

    // MARK: ANSI handling in the detector

    func testPromptWrappedInAnsiIsDetected() {
        let colored = "\u{1B}[1m\u{1B}[38;5;208mDo you want to proceed?\u{1B}[0m\r\n\u{1B}[2K\u{1B}[G"
        XCTAssertEqual(feedThenWait(colored, 3), .waiting)
        XCTAssertEqual(detector.waitingReason, "Do you want to proceed?")
    }

    func testCursorPositionedRowsAreSeparateLines() {
        // A TUI drawing two rows with CUP instead of newlines.
        let tui = "\u{1B}[10;1HBuilding…\u{1B}[11;1H? for shortcuts"
        detector.ingest(text: tui)
        XCTAssertEqual(detector.recentStreamLines, ["Building…", "? for shortcuts"])
    }

    func testEscapeSequenceSplitAcrossChunks() {
        detector.ingest(Array("Do you want\u{1B}[3".utf8))
        detector.ingest(Array("8;5;1m to proceed?\n".utf8))
        clock.advance(by: 3)
        XCTAssertEqual(detector.evaluate(), .waiting)
        XCTAssertEqual(detector.waitingReason, "Do you want to proceed?")
    }

    func testUTF8SplitAcrossChunks() {
        let bytes = Array("done\n❯ ".utf8)
        // Split inside the 3-byte "❯".
        let splitIndex = bytes.firstIndex(of: 0xE2)! + 1
        detector.ingest(bytes[..<splitIndex])
        detector.ingest(bytes[splitIndex...])
        clock.advance(by: 3)
        XCTAssertEqual(detector.evaluate(), .waiting)
        XCTAssertEqual(detector.recentStreamLines.last, "❯")
    }

    // MARK: Screen snapshots

    func testScreenSnapshotTakesPrecedenceOverStream() {
        detector.ingest(text: "Do you want to proceed?\n")
        clock.advance(by: 3)
        // The screen has since been redrawn: no prompt visible.
        XCTAssertEqual(detector.evaluate(screenLines: ["Compiling…", "", ""]), .working)
        XCTAssertEqual(detector.evaluate(screenLines: ["", "Run this command?", "  1. Yes", "  2. No", "", ""]), .waiting)
    }

    // MARK: Exit codes

    func testExitZeroIsDone() {
        detector.ingest(text: "bye\n")
        XCTAssertEqual(detector.processExited(rawWaitStatus: 0), .done)
        XCTAssertEqual(detector.exitStatus, .exited(code: 0))
    }

    func testNonZeroExitIsError() {
        // waitpid status for exit(1) is 1 << 8.
        XCTAssertEqual(detector.processExited(rawWaitStatus: 1 << 8), .error)
        XCTAssertEqual(detector.exitStatus, .exited(code: 1))
    }

    func testSignalIsError() {
        XCTAssertEqual(detector.processExited(rawWaitStatus: 9), .error)
        XCTAssertEqual(detector.exitStatus, .signaled(signal: 9))
    }

    func testUnknownExitIsError() {
        XCTAssertEqual(detector.processExited(rawWaitStatus: nil), .error)
    }

    func testExitIsFinalAndIgnoresLaterOutput() {
        detector.processExited(rawWaitStatus: 0)
        detector.ingest(text: "Do you want to proceed?\n")
        clock.advance(by: 60)
        XCTAssertEqual(detector.evaluate(), .done)
        XCTAssertNil(detector.waitingReason)
    }

    func testExitWhileWaitingClearsReason() {
        feedThenWait("Do you want to proceed?\n", 3)
        XCTAssertNotNil(detector.waitingReason)
        detector.processExited(rawWaitStatus: 2 << 8)
        XCTAssertEqual(detector.status, .error)
        XCTAssertNil(detector.waitingReason)
    }

    // MARK: Transitions

    func testWorkingToWaitingToWorkingToWaiting() {
        XCTAssertEqual(feedThenWait("Plan: inject a fake clock\n", 0.5), .working)
        XCTAssertEqual(feedThenWait("Do you want to proceed?\n❯ 1. Yes\n", 2.5), .waiting)
        let waitingSince = detector.statusChangedAt

        // User approves; agent prints more output.
        clock.advance(by: 10)
        detector.ingest(text: "Running go test…\n")
        XCTAssertEqual(detector.evaluate(), .working)
        XCTAssertGreaterThan(detector.statusChangedAt, waitingSince)
        XCTAssertNil(detector.waitingReason)

        XCTAssertEqual(feedThenWait("ok gateway/retry\n> ", 2), .waiting)
    }

    func testStatusChangedAtOnlyMovesOnChange() {
        feedThenWait("Do you want to proceed?\n", 3)
        let changed = detector.statusChangedAt
        clock.advance(by: 5)
        XCTAssertEqual(detector.evaluate(), .waiting)
        XCTAssertEqual(detector.statusChangedAt, changed)
    }

    func testIdleToWorkingOnNewOutput() {
        clock.advance(by: 40)
        XCTAssertEqual(detector.evaluate(), .idle)
        detector.ingest(text: "x")
        XCTAssertEqual(detector.evaluate(), .working)
    }

    func testIdleThresholdNeverBelowWaitingThreshold() {
        let config = StatusDetectorConfiguration(waitingQuietThreshold: 5, idleQuietThreshold: 1)
        XCTAssertEqual(config.idleQuietThreshold, 5)
    }

    func testBytesReceivedAndQuietDuration() {
        detector.ingest(Array("hello".utf8))
        XCTAssertEqual(detector.bytesReceived, 5)
        clock.advance(by: 1.25)
        XCTAssertEqual(detector.quietDuration, 1.25, accuracy: 0.0001)
    }
}
