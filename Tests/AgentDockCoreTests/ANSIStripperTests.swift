import XCTest
@testable import AgentDockCore

final class ANSIStripperTests: XCTestCase {
    func testPlainTextUnchanged() {
        XCTAssertEqual(ANSIStripper.strip("hello world\n"), "hello world\n")
    }

    func testSGRColorsRemoved() {
        XCTAssertEqual(ANSIStripper.strip("\u{1B}[1;32mok\u{1B}[0m done"), "ok done")
        XCTAssertEqual(ANSIStripper.strip("\u{1B}[38;2;255;128;0morange\u{1B}[m"), "orange")
    }

    func testEraseSequencesRemovedWithoutNewline() {
        XCTAssertEqual(ANSIStripper.strip("a\u{1B}[2Kb\u{1B}[Jc\u{1B}[0G"), "abc")
    }

    func testRowMovingSequencesBecomeNewlines() {
        XCTAssertEqual(ANSIStripper.strip("one\u{1B}[5;1Htwo"), "one\ntwo")
        XCTAssertEqual(ANSIStripper.strip("one\u{1B}[1Atwo"), "one\ntwo")
        XCTAssertEqual(ANSIStripper.strip("one\u{1B}[3Btwo"), "one\ntwo")
    }

    func testPrivateModeSequencesRemoved() {
        XCTAssertEqual(ANSIStripper.strip("\u{1B}[?25l\u{1B}[?2004hready\u{1B}[?25h"), "ready")
    }

    func testOSCWithBELRemoved() {
        XCTAssertEqual(ANSIStripper.strip("\u{1B}]0;my title\u{07}text"), "text")
    }

    func testOSCWithSTRemoved() {
        XCTAssertEqual(ANSIStripper.strip("\u{1B}]8;;https://example.com\u{1B}\\link\u{1B}]8;;\u{1B}\\"), "link")
    }

    func testDCSRemoved() {
        XCTAssertEqual(ANSIStripper.strip("a\u{1B}P1$r0m\u{1B}\\b"), "ab")
    }

    func testCharsetDesignationRemoved() {
        XCTAssertEqual(ANSIStripper.strip("\u{1B}(Bplain\u{1B})0"), "plain")
    }

    func testTwoCharEscapesRemoved() {
        XCTAssertEqual(ANSIStripper.strip("\u{1B}7saved\u{1B}8\u{1B}="), "saved")
    }

    func testControlCharactersDropped() {
        XCTAssertEqual(ANSIStripper.strip("bell\u{07}back\u{08}space"), "bellbackspace")
        XCTAssertEqual(ANSIStripper.strip("tab\there"), "tab here")
    }

    func testCarriageReturnAndNewlineKept() {
        XCTAssertEqual(ANSIStripper.strip("a\r\nb"), "a\r\nb")
    }

    func testUnicodeKept() {
        XCTAssertEqual(ANSIStripper.strip("\u{1B}[33m❯\u{1B}[0m ✻ Thinking… ✓"), "❯ ✻ Thinking… ✓")
    }

    func testSequenceSplitAcrossCalls() {
        var stripper = ANSIStripper()
        XCTAssertEqual(stripper.strip("red: \u{1B}["), "red: ")
        XCTAssertEqual(stripper.strip("31"), "")
        XCTAssertEqual(stripper.strip("mX\u{1B}"), "X")
        XCTAssertEqual(stripper.strip("[0mY"), "Y")
    }

    func testOSCSplitAcrossCalls() {
        var stripper = ANSIStripper()
        XCTAssertEqual(stripper.strip("\u{1B}]0;ti"), "")
        XCTAssertEqual(stripper.strip("tle\u{1B}"), "")
        XCTAssertEqual(stripper.strip("\\after"), "after")
    }
}

final class TerminalTextTests: XCTestCase {
    func testDropsEmptyAndBoxOnlyLines() {
        let text = "╭────╮\n│ hi │\n╰────╯\n\n   \nend"
        XCTAssertEqual(TerminalText.meaningfulLines(text), ["│ hi │", "end"])
    }

    func testTrimsTrailingWhitespace() {
        XCTAssertEqual(TerminalText.meaningfulLines("> \nabc   "), [">", "abc"])
    }

    func testCRLFIsOneLineBreak() {
        XCTAssertEqual(TerminalText.meaningfulLines("a\r\nb\r\n"), ["a", "b"])
    }

    func testBareCarriageReturnOverwrites() {
        XCTAssertEqual(TerminalText.meaningfulLines("progress 10%\rprogress 50%"), ["progress 50%"])
        XCTAssertEqual(TerminalText.meaningfulLines("abcdef\rXY"), ["XYcdef"])
    }
}
