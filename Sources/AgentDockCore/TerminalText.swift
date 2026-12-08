import Foundation

/// Turns raw PTY bytes into the text a person would read, well enough to inspect the last line.
///
/// This is not a second terminal emulator. It drops ANSI escapes, applies carriage return and
/// backspace, and leaves the visible lines for the status heuristic.
public enum TerminalText {
    public static func visibleText(from raw: String) -> String {
        applyEdits(stripEscapes(raw))
    }

    public static func lines(from raw: String) -> [String] {
        visibleText(from: raw)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)
    }

    public static func lastNonEmptyLine(from raw: String) -> String {
        for line in lines(from: raw).reversed() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if !trimmed.isEmpty {
                return trimmed
            }
        }
        return ""
    }

    /// True when the chunk would change the screen, ignoring color and cursor escapes.
    /// A blinking cursor must not reset the idle timer.
    public static func containsVisibleContent(_ raw: String) -> Bool {
        visibleText(from: raw).contains { !$0.isWhitespace }
    }

    static func stripEscapes(_ raw: String) -> String {
        var result = ""
        result.reserveCapacity(raw.count)
        var index = raw.startIndex
        while index < raw.endIndex {
            let character = raw[index]
            if character == "\u{1B}" {
                index = consumeEscape(raw, at: index)
                continue
            }
            if character == "\u{9B}" {
                index = consumeCSI(raw, from: raw.index(after: index))
                continue
            }
            if character == "\n" || character == "\r" || character == "\t" || character == "\u{8}" {
                result.append(character)
            } else if character == "\u{7F}" {
                result.append("\u{8}")
            } else if let scalar = character.unicodeScalars.first,
                      character.unicodeScalars.count == 1,
                      scalar.value < 32 || scalar.value == 0x9C {
                // Drop other C0 controls and the 8-bit string terminator.
            } else {
                result.append(character)
            }
            index = raw.index(after: index)
        }
        return result
    }

    private static func consumeEscape(_ raw: String, at escape: String.Index) -> String.Index {
        let next = raw.index(after: escape)
        guard next < raw.endIndex else { return raw.endIndex }
        let kind = raw[next]
        let afterKind = raw.index(after: next)
        switch kind {
        case "[":
            return consumeCSI(raw, from: afterKind)
        case "]", "P", "X", "^", "_":
            return consumeUntilStringTerminator(raw, from: afterKind)
        case "(", ")", "*", "+", "-", ".", "/":
            guard afterKind < raw.endIndex else { return raw.endIndex }
            return raw.index(after: afterKind)
        default:
            return afterKind
        }
    }

    private static func consumeCSI(_ raw: String, from start: String.Index) -> String.Index {
        var index = start
        while index < raw.endIndex {
            let character = raw[index]
            index = raw.index(after: index)
            if let scalar = character.unicodeScalars.first,
               character.unicodeScalars.count == 1,
               (0x40...0x7E).contains(scalar.value) {
                return index
            }
        }
        return raw.endIndex
    }

    private static func consumeUntilStringTerminator(_ raw: String, from start: String.Index) -> String.Index {
        var index = start
        while index < raw.endIndex {
            let character = raw[index]
            if character == "\u{7}" || character == "\u{9C}" {
                return raw.index(after: index)
            }
            if character == "\u{1B}" {
                let slash = raw.index(after: index)
                if slash < raw.endIndex, raw[slash] == "\\" {
                    return raw.index(after: slash)
                }
            }
            index = raw.index(after: index)
        }
        return raw.endIndex
    }

    private static func applyEdits(_ text: String) -> String {
        var lines: [[Character]] = [[]]
        var column = 0

        func ensureColumn() {
            let deficit = column - lines[lines.count - 1].count
            if deficit > 0 {
                lines[lines.count - 1].append(contentsOf: Array(repeating: " ", count: deficit))
            }
        }

        for character in text {
            switch character {
            case "\n":
                lines.append([])
                column = 0
            case "\r":
                column = 0
            case "\u{8}":
                if column > 0 {
                    column -= 1
                }
            case "\t":
                let spaces = 8 - (column % 8)
                for _ in 0..<spaces {
                    ensureColumn()
                    if column == lines[lines.count - 1].count {
                        lines[lines.count - 1].append(" ")
                    } else {
                        lines[lines.count - 1][column] = " "
                    }
                    column += 1
                }
            default:
                ensureColumn()
                if column == lines[lines.count - 1].count {
                    lines[lines.count - 1].append(character)
                } else {
                    lines[lines.count - 1][column] = character
                }
                column += 1
            }
        }
        return lines.map { String($0) }.joined(separator: "\n")
    }
}

/// Keeps a trailing partial UTF-8 sequence until the next chunk completes it.
public struct UTF8TailDecoder: Equatable, Sendable {
    public private(set) var remainder: [UInt8]
    public init(remainder: [UInt8] = []) {
        self.remainder = remainder
    }

    public mutating func append(_ bytes: [UInt8]) -> String {
        var buffer = remainder
        buffer.append(contentsOf: bytes)
        remainder = []
        return drain(&buffer)
    }

    private mutating func drain(_ buffer: inout [UInt8]) -> String {
        var text = ""
        while !buffer.isEmpty {
            if let decoded = String(bytes: buffer, encoding: .utf8) {
                text.append(decoded)
                buffer.removeAll()
                break
            }
            let maxTail = min(3, max(0, buffer.count - 1))
            var held = false
            if maxTail > 0 {
                for size in 1...maxTail {
                    let split = buffer.count - size
                    if let decoded = String(bytes: buffer[..<split], encoding: .utf8) {
                        text.append(decoded)
                        remainder = Array(buffer[split...])
                        buffer.removeAll()
                        held = true
                        break
                    }
                }
            }
            if held {
                break
            }
            buffer.removeFirst()
        }
        return text
    }
}
