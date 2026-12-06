import AppKit
import SwiftTerm

/// A `LocalProcessTerminalView` that reports output bytes and process exit through closures,
/// so `SessionController` can feed the status detector without becoming a SwiftTerm delegate.
///
/// One instance lives for the whole life of a session (owned by `SessionController`) and is
/// re-parented into whatever SwiftUI container is currently showing it, so switching tabs
/// never restarts the process.
final class AgentTerminalView: LocalProcessTerminalView {
    /// Called on the main queue with every chunk of output from the child process.
    var onOutput: ((ArraySlice<UInt8>) -> Void)?
    /// Called on the main queue when the child exits. The value is SwiftTerm's raw
    /// `waitpid` status (nil if the session ended because of an I/O error).
    var onExit: ((Int32?) -> Void)?

    override func dataReceived(slice: ArraySlice<UInt8>) {
        super.dataReceived(slice: slice) // renders into the terminal
        onOutput?(slice)
    }

    override func processTerminated(_ source: LocalProcess, exitCode: Int32?) {
        super.processTerminated(source, exitCode: exitCode)
        onExit?(exitCode)
    }

    /// The text of the rows currently visible on screen, top to bottom, trailing spaces trimmed.
    func visibleLines() -> [String] {
        let terminal = getTerminal()
        var lines: [String] = []
        lines.reserveCapacity(terminal.rows)
        for row in 0..<terminal.rows {
            lines.append(terminal.getLine(row: row)?.translateToString(trimRight: true) ?? "")
        }
        return lines
    }
}
