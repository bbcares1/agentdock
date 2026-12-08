import AgentDockCore
import AppKit
import SwiftTerm
import SwiftUI

@MainActor
final class TerminalRegistry {
    static let shared = TerminalRegistry()
    private var senders: [UUID: (String) -> Void] = [:]

    func register(_ id: UUID, sender: @escaping (String) -> Void) {
        senders[id] = sender
    }

    func unregister(_ id: UUID) {
        senders[id] = nil
    }

    func send(_ text: String, to id: UUID) {
        senders[id]?(text)
    }
}

@MainActor
final class TerminalCache {
    static let shared = TerminalCache()
    private var views: [UUID: AgentTerminalNSView] = [:]

    func view(for id: UUID) -> AgentTerminalNSView {
        if let existing = views[id] {
            return existing
        }
        let created = AgentTerminalNSView(frame: .zero)
        views[id] = created
        return created
    }

    func remove(_ id: UUID) {
        views.removeValue(forKey: id)?.stop()
        TerminalRegistry.shared.unregister(id)
    }
}

final class AgentTerminalNSView: LocalProcessTerminalView {
    var onOutput: ((Data) -> Void)?
    var onExit: ((Int32?) -> Void)?
    private var appliedToken: UUID?
    private var running = false

    func apply(launch: ProcessLaunch, token: UUID) {
        guard appliedToken != token else { return }
        if running {
            terminate()
            running = false
        }
        appliedToken = token
        running = true
        startProcess(
            executable: launch.executable,
            args: launch.arguments,
            environment: launch.environment,
            currentDirectory: launch.workingDirectory
        )
    }

    func stop() {
        onOutput = nil
        onExit = nil
        guard running else { return }
        terminate()
        running = false
    }

    override func dataReceived(slice: ArraySlice<UInt8>) {
        super.dataReceived(slice: slice)
        let data = Data(slice)
        let handler = onOutput
        DispatchQueue.main.async {
            handler?(data)
        }
    }

    override func processTerminated(_ source: LocalProcess, exitCode: Int32?) {
        running = false
        super.processTerminated(source, exitCode: exitCode)
        let handler = onExit
        DispatchQueue.main.async {
            handler?(exitCode)
        }
    }
}

struct TerminalHost: NSViewRepresentable {
    var sessionID: UUID
    var launch: ProcessLaunch
    var token: UUID
    var isSelected: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> AgentTerminalNSView {
        let view = TerminalCache.shared.view(for: sessionID)
        bind(view, context: context)
        view.apply(launch: launch, token: token)
        return view
    }

    func updateNSView(_ view: AgentTerminalNSView, context: Context) {
        bind(view, context: context)
        view.apply(launch: launch, token: token)
        if isSelected && !context.coordinator.didFocus {
            context.coordinator.didFocus = true
            DispatchQueue.main.async {
                view.window?.makeFirstResponder(view)
            }
        }
        if !isSelected {
            context.coordinator.didFocus = false
        }
    }

    final class Coordinator {
        var didFocus = false
    }

    private func bind(_ view: AgentTerminalNSView, context: Context) {
        let sessionID = sessionID
        view.onOutput = { data in
            AppRuntime.shared.store?.noteOutput(sessionID: sessionID, bytes: [UInt8](data))
        }
        view.onExit = { code in
            AppRuntime.shared.store?.noteExit(sessionID: sessionID, code: code)
        }
        TerminalRegistry.shared.register(sessionID) { text in
            view.send(txt: text)
        }
    }
}
