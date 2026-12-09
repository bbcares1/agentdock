import Foundation
import XCTest
import AgentDockCore
@testable import AgentDock

final class AgentLocatorTests: XCTestCase {
    func testScansLoginShellOnceAndRefreshesAfterInstallation() async throws {
        let manager = FileManager.default
        let directory = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? manager.removeItem(at: directory) }

        let shell = directory.appendingPathComponent("login-shell")
        let startupLog = directory.appendingPathComponent("startup.log")
        let runLog = directory.appendingPathComponent("run.log")
        let installed = directory.appendingPathComponent("agentdock-fixture")
        let pending = directory.appendingPathComponent("agentdock-pending")
        let agentScript = "#!/bin/sh\nprintf ran > \(ShellCommand.quote(runLog.path))\n"
        try agentScript.write(to: installed, atomically: true, encoding: .utf8)
        try agentScript.write(to: pending, atomically: true, encoding: .utf8)
        try manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: installed.path)

        let shellScript = """
        #!/bin/sh
        export ZDOTDIR=\(ShellCommand.quote(directory.path))
        exec /bin/zsh "$@"
        """
        try shellScript.write(to: shell, atomically: true, encoding: .utf8)
        try manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: shell.path)
        let startup = """
        export PATH=\(ShellCommand.quote(directory.path))
        printf 'startup\\n' >> \(ShellCommand.quote(startupLog.path))
        printf 'Shell startup text without a trailing newline'
        alias agentdock-alias='agentdock-fixture'
        agentdock-function() { agentdock-fixture; }
        """
        try startup.write(to: directory.appendingPathComponent(".zshrc"), atomically: true, encoding: .utf8)

        let names = ["agentdock-fixture", "agentdock-alias", "agentdock-function", "agentdock-pending", "agentdock-missing"]
        let agents = names.map { AgentKind(id: $0, displayName: $0, executable: $0) }
        let firstScan = await AgentLocator.resolveAll(agents, shellPath: shell.path)
        XCTAssertEqual(names.map { firstScan[$0] }, [.available, .available, .available, .unavailable, .unavailable])
        XCTAssertEqual(try String(contentsOf: startupLog, encoding: .utf8), "startup\n")

        try manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: pending.path)
        let secondScan = await AgentLocator.resolveAll(agents, shellPath: shell.path)
        XCTAssertEqual(secondScan["agentdock-pending"], .available)
        XCTAssertEqual(try String(contentsOf: startupLog, encoding: .utf8), "startup\nstartup\n")
        XCTAssertFalse(manager.fileExists(atPath: runLog.path))
    }
}
