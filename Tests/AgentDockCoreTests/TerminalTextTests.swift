import XCTest
import AgentDockCore

final class TerminalTextTests: XCTestCase {
    func testStripsColorAndTitles() {
        let raw = "\u{1B}[31mred\u{1B}[0m \u{1B}]0;title\u{7}ok"
        XCTAssertEqual(TerminalText.visibleText(from: raw), "red ok")
    }

    func testCarriageReturnOverwrites() {
        XCTAssertEqual(TerminalText.visibleText(from: "hello\rworld"), "world")
        XCTAssertEqual(TerminalText.visibleText(from: "hello\rhi"), "hillo")
    }

    func testBackspaceOverwrites() {
        XCTAssertEqual(TerminalText.lastNonEmptyLine(from: "ab\u{8}c"), "ac")
    }

    func testTabExpands() {
        XCTAssertEqual(TerminalText.visibleText(from: "a\tb"), "a       b")
    }

    func testCursorBlinkIsNotVisibleContent() {
        XCTAssertFalse(TerminalText.containsVisibleContent("\u{1B}[0m\u{1B}[?25h"))
        XCTAssertTrue(TerminalText.containsVisibleContent("\u{1B}[32m$\u{1B}[0m"))
    }

    func testClearedScreenKeepsTheLastPrompt() {
        let raw = "noise\n\u{1B}[2J\u{1B}[Hready?"
        XCTAssertEqual(TerminalText.lastNonEmptyLine(from: raw), "ready?")
    }

    func testUTF8TailDecoder() {
        var decoder = UTF8TailDecoder()
        let bytes = Array("héllo".utf8)
        let split = 2
        let first = decoder.append(Array(bytes.prefix(split)))
        let second = decoder.append(Array(bytes.suffix(from: split)))
        XCTAssertEqual(first + second, "héllo")
        XCTAssertEqual(decoder.remainder, [])
    }
}
