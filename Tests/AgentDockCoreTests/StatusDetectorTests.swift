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

    /// Claude Code's empty input box: ready for an instruction, not asking anything.
    func testClaudeShortcutsHintIsIdle() {
        let screen = """
        ╭──────────────────────────────────────╮
        │ >                                    │
        ╰──────────────────────────────────────╯
          ? for shortcuts
        """
        XCTAssertEqual(feedThenWait(screen, 3), .idle)
        XCTAssertNil(detector.waitingReason)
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

    func testHeavyCheckPromptCharIsIdle() {
        XCTAssertEqual(feedThenWait("Done editing.\n❯ ", 3), .idle)
    }

    func testGreaterThanPromptIsIdle() {
        XCTAssertEqual(feedThenWait("All tests passed.\n> ", 3), .idle)
    }

    func testBoxedGreaterThanPromptIsIdle() {
        XCTAssertEqual(feedThenWait("│ > Try \"fix lint errors\"  │\n", 3), .idle)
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

    func testShellStylePromptAtEndOfLastLineIsIdle() {
        XCTAssertEqual(feedThenWait("me@mac api-gateway % ", 3), .idle)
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
        XCTAssertEqual(detector.evaluate(), .idle)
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

    private func answerDialog(elapsed: String) -> [String] {
        [
            "◆ Ask Red or blue?",
            "◆ Waiting for answers: Red or blue?…                           \(elapsed) [stop]",
            "",
            "Red or blue?",
            "",
            "1 (●) Red",
            "2 (○) Blue",
            "z (○) Type your answer here",
            "↑/↓ navigate · y copy                                     Enter:submit",
            "Tab:next answer | Esc:unselect | Shift+x:dismiss | Ctrl+e:expand thinking"
        ]
    }

    func testAnswerDialogInScreenshotIsWaiting() {
        clock.advance(by: 3)
        XCTAssertEqual(detector.evaluate(screenLines: answerDialog(elapsed: "6.3s")), .waiting)
        XCTAssertTrue(detector.waitingReason?.hasPrefix("◆ Waiting for answers: Red or blue?") == true)
    }

    func testAnswerDialogStaysWaitingWhileTimerRepaints() {
        for elapsed in ["0.5s", "1.0s", "1.5s", "2.0s", "2.5s"] {
            let screen = answerDialog(elapsed: elapsed)
            detector.ingest(text: "\u{1B}[12;1H\(screen[1])")
            clock.advance(by: 0.5)
            XCTAssertEqual(detector.evaluate(screenLines: screen), .waiting)
        }

        detector.ingest(text: "Processing answer…")
        XCTAssertEqual(detector.evaluate(screenLines: ["Processing answer… [stop]"]), .working)
        XCTAssertNil(detector.waitingReason)
    }

    func testAnswerDialogInTranscriptDoesNotOverrideReadyPrompt() {
        let screen = answerDialog(elapsed: "6.3s") + ["❯", "? for shortcuts"]
        clock.advance(by: 3)
        XCTAssertEqual(detector.evaluate(screenLines: screen), .idle)
    }

    func testSubmitHintAloneDoesNotMakeEmptyPromptWaiting() {
        clock.advance(by: 3)
        XCTAssertEqual(detector.evaluate(screenLines: ["❯", "Enter:submit"]), .idle)
    }

    func testPlainWaitingForInputPromptUsesQuietThreshold() {
        XCTAssertEqual(feedThenWait("Waiting for your input:\n", 1), .working)
        clock.advance(by: 1)
        XCTAssertEqual(detector.evaluate(), .waiting)
    }

    func testWaitingForResponseWithoutUserPromptStaysWorking() {
        XCTAssertEqual(feedThenWait("Waiting for response:\n", 3), .working)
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

// MARK: Resize redraws

extension StatusDetectorTests {
    /// Regression: the waiting bar shrinks the terminal, the agent repaints on SIGWINCH, and
    /// that repaint used to flip the status back to working every ~2 s.
    func testRedrawAfterResizeKeepsWaiting() {
        XCTAssertEqual(feedThenWait("Do you want to proceed?\n", 2.0), .waiting)
        let changedAt = detector.statusChangedAt

        detector.terminalResized()
        clock.advance(by: 0.1)
        XCTAssertFalse(detector.ingest(text: "\u{1B}[2J\u{1B}[HDo you want to proceed?\n"))
        XCTAssertEqual(detector.evaluate(), .waiting)

        clock.advance(by: 2.0)
        XCTAssertEqual(detector.evaluate(), .waiting)
        XCTAssertEqual(detector.statusChangedAt, changedAt)
    }

    func testOutputAfterResizeGraceCountsAsActivity() {
        XCTAssertEqual(feedThenWait("Do you want to proceed?\n", 2.0), .waiting)
        detector.terminalResized()
        clock.advance(by: 1.5)
        XCTAssertTrue(detector.ingest(text: "Running tool…\n"))
        XCTAssertEqual(detector.evaluate(), .working)
    }
}

// MARK: Idle vs waiting

extension StatusDetectorTests {
    /// A freshly started Claude Code session that has not been given anything to do.
    func testFreshClaudeCodeScreenIsIdle() {
        let screen = [
            "╭───────────────────────────────────────────╮",
            "│ ✻ Welcome to Claude Code!                 │",
            "│   /help for help, /status for your setup  │",
            "╰───────────────────────────────────────────╯",
            "",
            " Tips for getting started:",
            " 1. Ask Claude to create a new app or clone a repository",
            " 2. Use Claude to help with file analysis, editing, bash commands and git",
            "",
            "╭───────────────────────────────────────────╮",
            "│ > Try \"how does <filepath> work?\"         │",
            "╰───────────────────────────────────────────╯",
            "  ? for shortcuts"
        ]
        clock.advance(by: 3)
        XCTAssertEqual(detector.evaluate(screenLines: screen), .idle)
    }

    /// The agent's last reply ends with a question, but its input box is open: idle.
    func testQuestionInReplyAboveOpenInputBoxIsIdle() {
        let screen = [
            "⏺ All 42 tests pass. Want me to commit this?",
            "╭───────────────────────────────────────────╮",
            "│ >                                         │",
            "╰───────────────────────────────────────────╯",
            "  ? for shortcuts"
        ]
        clock.advance(by: 3)
        XCTAssertEqual(detector.evaluate(screenLines: screen), .idle)
    }

    func testNumberedSelectionMenuIsWaiting() {
        let screen = [
            "Choose an option:",
            "❯ 1. Apply patch",
            "  2. Skip"
        ]
        clock.advance(by: 3)
        XCTAssertEqual(detector.evaluate(screenLines: screen), .waiting)
        XCTAssertEqual(detector.waitingReason, "❯ 1. Apply patch")
    }

    /// Typing into the CLI echoes characters back; that is not the agent working.
    func testKeystrokeEchoDoesNotLeaveWaiting() {
        XCTAssertEqual(feedThenWait("Do you want to proceed?\n❯ 1. Yes\n  2. No\n", 3), .waiting)
        detector.userTyped()
        clock.advance(by: 0.05)
        XCTAssertFalse(detector.ingest(text: "\u{1B}[2A❯ 1. Yes\n  2. No\n"))
        XCTAssertEqual(detector.evaluate(), .waiting)
    }

    func testOutputAfterKeystrokeEchoCountsAsActivity() {
        XCTAssertEqual(feedThenWait("Do you want to proceed?\n", 3), .waiting)
        detector.userTyped()
        clock.advance(by: 0.6)
        XCTAssertTrue(detector.ingest(text: "Running go test…\n"))
        XCTAssertEqual(detector.evaluate(), .working)
    }

    func testBusyHintBeatsInputBox() {
        let screen = [
            "✻ Thinking… (12s · esc to interrupt)",
            "╭──────────────╮",
            "│ >            │",
            "╰──────────────╯",
            "  ? for shortcuts"
        ]
        clock.advance(by: 3)
        XCTAssertEqual(detector.evaluate(screenLines: screen), .working)
    }
}

// MARK: Invisible output

extension StatusDetectorTests {
    /// Claude Code keeps animating the terminal title (OSC 0) while an AskUserQuestion menu
    /// waits for an answer. Those bytes change nothing on screen and must not mean "working".
    func testTitleSpinnerDoesNotKeepSessionWorking() {
        let menu = [
            "□ Color",
            "Red or blue?",
            "❯ 1. Red",
            "     Choose red.",
            "  2. Blue",
            "     Choose blue.",
            "  3. Type something.",
            "────────────────────",
            "  4. Chat about this",
            "Enter to select · ↑/↓ to navigate · Esc to cancel"
        ]
        detector.ingest(text: menu.joined(separator: "\n"))
        for frame in ["✳", "✶", "✻", "✽", "✢", "·"] {
            clock.advance(by: 0.5)
            XCTAssertFalse(detector.ingest(text: "\u{1B}]0;\(frame) Claude Code\u{07}\u{1B}[?25l"))
        }
        XCTAssertEqual(detector.evaluate(screenLines: menu), .waiting)
    }

    func testVisibleOutputStillCountsAsActivity() {
        XCTAssertEqual(feedThenWait("Do you want to proceed?\n", 3), .waiting)
        XCTAssertTrue(detector.ingest(text: "\u{1B}[2K\r✻ Thinking…"))
        XCTAssertEqual(detector.evaluate(), .working)
    }
}

// MARK: Idle vs done

extension StatusDetectorTests {
    private var claudeInputBox: [String] {
        ["╭──────────╮", "│ >        │", "╰──────────╯", "  ? for shortcuts"]
    }

    /// Back at the prompt after `seconds` of streaming output.
    private func runTask(for seconds: TimeInterval) -> SessionStatus {
        var elapsed: TimeInterval = 0
        while elapsed < seconds {
            detector.ingest(text: "⏺ working…\n")
            clock.advance(by: 0.5)
            elapsed += 0.5
            detector.evaluate()
        }
        clock.advance(by: 2)
        return detector.evaluate(screenLines: claudeInputBox)
    }

    func testStartupPromptIsIdleThenFinishedTaskIsDone() {
        clock.advance(by: 3)
        XCTAssertEqual(detector.evaluate(screenLines: claudeInputBox), .idle)
        XCTAssertEqual(detector.completedTaskCount, 0)

        XCTAssertEqual(runTask(for: 5), .done)
        XCTAssertEqual(detector.completedTaskCount, 1)
        XCTAssertEqual(detector.lastTaskDuration ?? 0, 7, accuracy: 0.6)
    }

    func testShortBlipReturnsToPreviousReadyStatus() {
        clock.advance(by: 3)
        XCTAssertEqual(detector.evaluate(screenLines: claudeInputBox), .idle)
        // A redraw shorter than the minimum task: idle stays idle.
        XCTAssertEqual(runTask(for: 0.5), .idle)
        XCTAssertEqual(detector.completedTaskCount, 0)

        XCTAssertEqual(runTask(for: 5), .done)
        // A blip after a finished task: back to done, without counting a new task.
        XCTAssertEqual(runTask(for: 0.5), .done)
        XCTAssertEqual(detector.completedTaskCount, 1)
    }

    func testTaskWithQuestionInTheMiddleIsOneTask() {
        clock.advance(by: 3)
        XCTAssertEqual(detector.evaluate(screenLines: claudeInputBox), .idle)
        detector.ingest(text: "⏺ working…\n")
        XCTAssertEqual(detector.evaluate(), .working)
        clock.advance(by: 2)
        XCTAssertEqual(detector.evaluate(screenLines: ["Do you want to proceed?", "❯ 1. Yes", "  2. No"]), .waiting)
        XCTAssertEqual(runTask(for: 2), .done)
        XCTAssertEqual(detector.completedTaskCount, 1)
    }

    func testStartupQuestionIsNotATask() {
        // e.g. "Do you trust the files in this folder?" right after launch.
        clock.advance(by: 3)
        XCTAssertEqual(detector.evaluate(screenLines: ["Do you trust the files in this folder?", "❯ 1. Yes", "  2. No"]), .waiting)
        detector.ingest(text: "ok\n")
        clock.advance(by: 2)
        XCTAssertEqual(detector.evaluate(screenLines: claudeInputBox), .idle)
    }

    func testExitAfterDoneKeepsDoneButMovesChangedAt() {
        XCTAssertEqual(runTask(for: 5), .idle) // the first prompt after launch is startup, not a task
        XCTAssertEqual(runTask(for: 5), .done)
        let doneAt = detector.statusChangedAt
        clock.advance(by: 10)
        XCTAssertEqual(detector.processExited(rawWaitStatus: 0), .done)
        XCTAssertGreaterThan(detector.statusChangedAt, doneAt)
    }
}
