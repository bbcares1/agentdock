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

    /// Both SwiftTerm delegate properties are weak.
    private lazy var delegateRelay = TerminalDelegateRelay(owner: self)

    override init(frame: CGRect) {
        super.init(frame: frame)
        terminalDelegate = delegateRelay
        processDelegate = delegateRelay
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        terminalDelegate = delegateRelay
        processDelegate = delegateRelay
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

/// Keeps SwiftTerm's PTY callbacks while blocking clipboard access requested by terminal output.
/// The inherited AppKit Copy and Paste actions use the pasteboard directly.
private final class TerminalDelegateRelay: TerminalViewDelegate, LocalProcessTerminalViewDelegate {
    private weak var owner: AgentTerminalView?

    init(owner: AgentTerminalView) {
        self.owner = owner
    }

    func clipboardCopy(source: TerminalView, content: Data) {}

    func clipboardRead(source: TerminalView) -> Data? { nil }

    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
        owner?.sizeChanged(source: source, newCols: newCols, newRows: newRows)
    }

    func setTerminalTitle(source: TerminalView, title: String) {
        owner?.setTerminalTitle(source: source, title: title)
    }

    func send(source: TerminalView, data: ArraySlice<UInt8>) {
        owner?.send(source: source, data: data)
    }

    func scrolled(source: TerminalView, position: Double) {
        owner?.scrolled(source: source, position: position)
    }

    func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {
        owner?.requestOpenLink(source: source, link: link, params: params)
    }

    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {
        owner?.rangeChanged(source: source, startY: startY, endY: endY)
    }

    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {
        owner?.onResize?()
    }

    func setTerminalTitle(source: LocalProcessTerminalView, title: String) {}

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}

    func processTerminated(source: TerminalView, exitCode: Int32?) {}
}
