import Foundation

/// Removes ANSI / VT escape sequences and control characters from terminal output,
/// leaving roughly the text a human would read.
///
/// It is *stateful*: an escape sequence split across two chunks of PTY output is
/// still removed correctly, because the parser state carries over between calls.
///
/// Cursor-movement sequences that move to another row (CUP, CUU, CUD, CNL, CPL, VPA)
/// are replaced with a newline, because full-screen TUIs (Claude Code, Codex, ...)
/// position text with them instead of printing `\n`. That keeps distinct screen rows
/// on distinct lines in the stripped text.
public struct ANSIStripper {
    private enum State {
        case ground
        case escape            // saw ESC
        case escapeIntermediate // ESC followed by 0x20-0x2F (e.g. ESC ( B): one more char to swallow
        case csi               // ESC [ ... final
        case osc               // ESC ] ... BEL or ST
        case oscEscape         // ESC seen inside OSC (maybe ST = ESC \)
        case controlString     // DCS / SOS / PM / APC ... ST
        case controlStringEscape
    }

    private var state: State = .ground

    /// CSI final bytes that move the cursor to a different row.
    private static let rowMovingCSIFinals: Set<Unicode.Scalar> = ["A", "B", "E", "F", "H", "f", "d"]

    public init() {}

    /// Strip one chunk. Call repeatedly with consecutive chunks of the same stream.
    public mutating func strip(_ input: String) -> String {
        var output = String.UnicodeScalarView()
        output.reserveCapacity(input.unicodeScalars.count)

        for scalar in input.unicodeScalars {
            let value = scalar.value
            switch state {
            case .ground:
                switch value {
                case 0x1B:
                    state = .escape
                case 0x0A, 0x0D:
                    output.append(scalar)
                case 0x09:
                    output.append(" ")
                case 0x9B: // C1 CSI
                    state = .csi
                case 0x9D: // C1 OSC
                    state = .osc
                case 0x00...0x1F, 0x7F, 0x80...0x9F:
                    break // other C0 / C1 controls (BEL, BS, ...) are dropped
                default:
                    output.append(scalar)
                }

            case .escape:
                switch value {
                case 0x5B: state = .csi             // [
                case 0x5D: state = .osc             // ]
                case 0x50, 0x58, 0x5E, 0x5F:        // P X ^ _
                    state = .controlString
                case 0x20...0x2F:                   // ( ) * + # % ... take one more char
                    state = .escapeIntermediate
                case 0x1B:
                    state = .escape
                default:
                    // Two-character sequence (ESC 7, ESC 8, ESC =, ESC M, ...). ESC E / ESC D / ESC M move rows.
                    if scalar == "E" || scalar == "D" || scalar == "M" {
                        output.append("\n")
                    }
                    state = .ground
                }

            case .escapeIntermediate:
                state = .ground

            case .csi:
                switch value {
                case 0x40...0x7E:
                    if Self.rowMovingCSIFinals.contains(scalar) {
                        output.append("\n")
                    }
                    state = .ground
                case 0x1B:
                    state = .escape // malformed; restart
                default:
                    break // parameters (0x30-0x3F) and intermediates (0x20-0x2F)
                }

            case .osc:
                switch value {
                case 0x07: state = .ground
                case 0x9C: state = .ground
                case 0x1B: state = .oscEscape
                default: break
                }

            case .oscEscape:
                // ESC \ is ST; anything else means we are still inside the OSC string.
                state = value == 0x5C ? .ground : .osc

            case .controlString:
                switch value {
                case 0x1B: state = .controlStringEscape
                case 0x9C, 0x07: state = .ground
                default: break
                }

            case .controlStringEscape:
                state = value == 0x5C ? .ground : .controlString
            }
        }
        return String(output)
    }

    /// Convenience for one-shot stripping of a complete string.
    public static func strip(_ input: String) -> String {
        var stripper = ANSIStripper()
        return stripper.strip(input)
    }
}

/// Helpers for turning stripped terminal text into "screen-ish" lines.
public enum TerminalText {
    /// Splits text into lines, honouring carriage returns the way a terminal would
    /// (text after a bare `\r` overwrites the start of the line), trims trailing
    /// whitespace, and drops lines that are empty or consist only of box-drawing characters.
    public static func meaningfulLines(_ text: String) -> [String] {
        // Note: in Swift "\r\n" is a single Character, so normalise it before splitting.
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        var result: [String] = []
        for rawLine in normalized.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = applyCarriageReturns(String(rawLine))
            let trimmed = trimTrailingWhitespace(line)
            if isMeaningful(trimmed) {
                result.append(trimmed)
            }
        }
        return result
    }

    /// "progress 10%\rprogress 50%" -> "progress 50%". "abcdef\rXY" -> "XYcdef".
    static func applyCarriageReturns(_ line: String) -> String {
        guard line.contains("\r") else { return line }
        var segments = line.split(separator: "\r", omittingEmptySubsequences: false).map(Array.init)
        // A trailing "\r" (as in "\r\n" line endings) yields an empty last segment; ignore it.
        while segments.count > 1, segments.last?.isEmpty == true {
            segments.removeLast()
        }
        var buffer: [Character] = []
        for segment in segments {
            for (index, character) in segment.enumerated() {
                if index < buffer.count {
                    buffer[index] = character
                } else {
                    buffer.append(character)
                }
            }
        }
        return String(buffer)
    }

    static func trimTrailingWhitespace(_ line: String) -> String {
        var scalars = Array(line.unicodeScalars)
        while let last = scalars.last, CharacterSet.whitespaces.contains(last) {
            scalars.removeLast()
        }
        var view = String.UnicodeScalarView()
        view.append(contentsOf: scalars)
        return String(view)
    }

    /// A line is meaningful if it contains something other than whitespace and
    /// box-drawing / block characters (U+2500-U+259F).
    static func isMeaningful(_ line: String) -> Bool {
        line.unicodeScalars.contains { scalar in
            !CharacterSet.whitespaces.contains(scalar) && !(0x2500...0x259F).contains(scalar.value)
        }
    }
}
