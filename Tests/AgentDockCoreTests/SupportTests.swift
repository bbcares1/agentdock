import XCTest
@testable import AgentDockCore

final class ExitStatusTests: XCTestCase {
    func testDecodesWaitStatus() {
        XCTAssertEqual(ExitStatus(rawWaitStatus: 0), .exited(code: 0))
        XCTAssertEqual(ExitStatus(rawWaitStatus: 1 << 8), .exited(code: 1))
        XCTAssertEqual(ExitStatus(rawWaitStatus: 127 << 8), .exited(code: 127))
        XCTAssertEqual(ExitStatus(rawWaitStatus: 15), .signaled(signal: 15))
        XCTAssertEqual(ExitStatus(rawWaitStatus: 0x7F), .unknown)
        XCTAssertEqual(ExitStatus(rawWaitStatus: nil), .unknown)
    }

    func testSuccessAndDescriptions() {
        XCTAssertTrue(ExitStatus.exited(code: 0).isSuccess)
        XCTAssertFalse(ExitStatus.exited(code: 1).isSuccess)
        XCTAssertEqual(ExitStatus.exited(code: 1).shortDescription, "exit code 1")
        XCTAssertEqual(ExitStatus.signaled(signal: 9).shortDescription, "killed by signal 9")
    }
}

final class StatusSummaryTests: XCTestCase {
    func testCountsAndMostUrgent() {
        let summary = StatusSummary([.working, .working, .waiting, .done, .error, .idle])
        XCTAssertEqual(summary.count(.working), 2)
        XCTAssertEqual(summary.count(.waiting), 1)
        XCTAssertEqual(summary.count(.done), 1)
        XCTAssertEqual(summary.total, 6)
        XCTAssertEqual(summary.mostUrgent, .error)
        XCTAssertEqual(summary.dockBadgeLabel, "1")
    }

    func testPriorityOrder() {
        XCTAssertEqual(StatusSummary([.working, .waiting]).mostUrgent, .waiting)
        XCTAssertEqual(StatusSummary([.done, .working]).mostUrgent, .working)
        XCTAssertEqual(StatusSummary([.done, .idle]).mostUrgent, .idle)
        XCTAssertNil(StatusSummary([]).mostUrgent)
    }

    func testNoBadgeWithoutWaiting() {
        XCTAssertNil(StatusSummary([.working, .error]).dockBadgeLabel)
    }
}

final class ShellCommandTests: XCTestCase {
    func testQuote() {
        XCTAssertEqual(ShellCommand.quote("plain"), "'plain'")
        XCTAssertEqual(ShellCommand.quote("it's"), #"'it'\''s'"#)
        XCTAssertEqual(ShellCommand.quote("a b $HOME"), "'a b $HOME'")
    }

    func testLaunchScript() {
        XCTAssertEqual(
            ShellCommand.launchScript(directory: "/Users/me/code/api gateway", command: ["claude"]),
            "cd '/Users/me/code/api gateway' && claude"
        )
        XCTAssertEqual(
            ShellCommand.launchScript(directory: "/tmp/x", command: ["codex", "--model", "o'3"]),
            #"cd '/tmp/x' && codex '--model' 'o'\''3'"#
        )
        XCTAssertEqual(
            ShellCommand.launchScript(directory: "/tmp", command: ["my agent"]),
            "cd '/tmp' && 'my agent'"
        )
    }

    func testPlainWord() {
        XCTAssertTrue(ShellCommand.isPlainWord("cursor-agent"))
        XCTAssertTrue(ShellCommand.isPlainWord("/opt/homebrew/bin/gemini"))
        XCTAssertFalse(ShellCommand.isPlainWord("-rf"))
        XCTAssertFalse(ShellCommand.isPlainWord("a;b"))
        XCTAssertFalse(ShellCommand.isPlainWord(""))
    }

    func testLoginShellArguments() {
        XCTAssertEqual(ShellCommand.loginShellArguments(script: "true"), ["-l", "-i", "-c", "true"])
    }

    func testAvailabilityScriptAndParsing() {
        let script = ShellCommand.availabilityScript(binary: "claude")
        XCTAssertTrue(script.contains("command -v 'claude'"))
        let marker = ShellCommand.resolveMarker
        let noisy = "Welcome to zsh!\n\(marker)/opt/homebrew/bin/claude\(marker)\n"
        XCTAssertEqual(ShellCommand.parseAvailabilityOutput(noisy), "/opt/homebrew/bin/claude")
        XCTAssertNil(ShellCommand.parseAvailabilityOutput("\(marker)\(marker)\n"))
        XCTAssertNil(ShellCommand.parseAvailabilityOutput("garbage"))
    }

    func testBuiltInAgents() {
        let agents = AgentKind.builtIn
        XCTAssertEqual(agents.map(\.executable), [
            "claude", "codex", "grok", "cursor-agent", "copilot", "muse", "dsh", "zcode",
            "opencode", "mimo", "amp", "openclaude", "agy", "pi", "omp", "hermes",
            "devin", "goose", "auggie", "autohand", "crush", "cline", "codebuddy", "codebuff",
            "freebuff", "command-code", "cn", "droid", "kilo", "kimi", "kiro-cli", "vibe",
            "qwen", "acli", "gemini"
        ])
        XCTAssertEqual(Set(agents.map(\.id)).count, agents.count)
        XCTAssertEqual(agents.filter { !$0.arguments.isEmpty }.map(\.commandWords), [
            ["dsh", "tui"], ["goose", "session"], ["kiro-cli", "chat"], ["acli", "rovodev", "run"]
        ])
    }
}

final class DurationFormattingTests: XCTestCase {
    func testCompact() {
        XCTAssertEqual(DurationFormatting.compact(2), "now")
        XCTAssertEqual(DurationFormatting.compact(12), "12 s")
        XCTAssertEqual(DurationFormatting.compact(72), "1 m")
        XCTAssertEqual(DurationFormatting.compact(11 * 60 + 59), "11 m")
        XCTAssertEqual(DurationFormatting.compact(7_300), "2 h")
        XCTAssertEqual(DurationFormatting.compact(200_000), "2 d")
        XCTAssertEqual(DurationFormatting.compact(-5), "now")
    }

    func testPrecise() {
        XCTAssertEqual(DurationFormatting.precise(8), "8 s")
        XCTAssertEqual(DurationFormatting.precise(72), "1 m 12 s")
        XCTAssertEqual(DurationFormatting.precise(120), "2 m")
        XCTAssertEqual(DurationFormatting.precise(7_500), "2 h 5 m")
        XCTAssertEqual(DurationFormatting.precise(3_600), "1 h")
    }
}

final class UTF8BoundaryTests: XCTestCase {
    func testCompletePrefix() {
        let check = Array("a❯".utf8) // 61 E2 9D AF
        XCTAssertEqual(UTF8Boundary.completePrefixLength(check), 4)
        XCTAssertEqual(UTF8Boundary.completePrefixLength(Array(check.prefix(3))), 1)
        XCTAssertEqual(UTF8Boundary.completePrefixLength(Array(check.prefix(2))), 1)
        XCTAssertEqual(UTF8Boundary.completePrefixLength([]), 0)
        XCTAssertEqual(UTF8Boundary.completePrefixLength([0xFF]), 1)
    }
}
