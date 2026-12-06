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
    /// Called on the main queue after the PTY window size changed (the child gets SIGWINCH
    /// and will usually repaint its whole screen).
    var onResize: (() -> Void)?
    /// Called on the main queue when the user types into the terminal (keys, paste).
    var onUserInput: (() -> Void)?

    /// `processDelegate` is weak, so the view keeps its delegate alive itself.
    private lazy var resizeRelay = ResizeRelay(owner: self)

    override init(frame: CGRect) {
        super.init(frame: frame)
        processDelegate = resizeRelay
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        processDelegate = resizeRelay
    }

    override func dataReceived(slice: ArraySlice<UInt8>) {
        super.dataReceived(slice: slice) // renders into the terminal
        onOutput?(slice)
    }

    /// SwiftTerm routes the user's keystrokes (and pastes) through here to the PTY.
    override func send(source: TerminalView, data: ArraySlice<UInt8>) {
        onUserInput?()
        super.send(source: source, data: data)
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

/// Forwards SwiftTerm's "PTY size changed" callback to `AgentTerminalView.onResize`.
private final class ResizeRelay: LocalProcessTerminalViewDelegate {
    private weak var owner: AgentTerminalView?

    init(owner: AgentTerminalView) {
        self.owner = owner
    }

    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {
        owner?.onResize?()
    }

    func setTerminalTitle(source: LocalProcessTerminalView, title: String) {}

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}

    func processTerminated(source: TerminalView, exitCode: Int32?) {}
}
