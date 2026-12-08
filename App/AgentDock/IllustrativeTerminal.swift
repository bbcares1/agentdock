import SwiftUI

#if DEBUG
struct IllustrativeTerminal: View {
    var session: LiveSession

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    row(line)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(24)
            .padding(.bottom, session.status == .waiting ? 220 : 0)
        }
        .background(Color.black)
    }

    private var lines: [TranscriptLine] {
        if session.name == "Retry test fix" {
            return Self.hero
        }
        return [
            .plain("\(session.agentName) · \(session.projectName)"),
            .plain(session.status == .error ? "Exit code \(session.exitCode ?? 1)" : session.status.label),
        ]
    }

    @ViewBuilder
    private func row(_ line: TranscriptLine) -> some View {
        switch line {
        case .path(let path, let branch):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(path).foregroundStyle(.secondary)
                Text("on").foregroundStyle(.secondary)
                Text(branch).foregroundStyle(.green)
            }
            .font(.system(.body, design: .monospaced))
        case .prompt(let text):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(">")
                Text(text)
            }
            .font(.system(.body, design: .monospaced))
        case .tool(let name, let detail, let dot):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Circle().fill(dot).frame(width: 7, height: 7)
                if !name.isEmpty {
                    Text(name).foregroundStyle(dot)
                }
                Text(detail)
            }
            .font(.system(.body, design: .monospaced))
        case .plain(let text):
            Text(text)
                .font(.system(.body, design: .monospaced))
        case .success(let text):
            Text(text)
                .font(.system(.body, design: .monospaced))
                .foregroundStyle(.green)
        case .spacer:
            Color.clear.frame(height: 8)
        }
    }

    private static let hero: [TranscriptLine] = [
        .path("~/code/api-gateway", "main"),
        .prompt("Fix the flaky TestRetryBackoff. It fails about 1 run in 20."),
        .spacer,
        .tool("Read", "retry_test.go, backoff.go", .white),
        .plain("The test sleeps a fixed 50 ms and races the timer in Backoff."),
        .plain("Plan: inject a fake clock, drop the sleep, add a jitter test."),
        .spacer,
        .tool("Edit", "backoff.go  +14 −6", .green),
        .tool("Edit", "retry_test.go  +9 −11", .green),
        .tool("Bash", "go test ./... -run TestRetryBackoff -count=20", .white),
        .success("ok  gateway/retry  0.412s"),
        .spacer,
        .tool("", "Now I want to run the full suite with the race detector.", .orange),
    ]
}

private enum TranscriptLine {
    case path(String, String)
    case prompt(String)
    case tool(String, String, Color)
    case plain(String)
    case success(String)
    case spacer
}
#endif
