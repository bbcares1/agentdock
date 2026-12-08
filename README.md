# AgentDock

AgentDock is a native macOS app for one developer who runs several terminal coding agents at once. One window shows which agent is working and which one is waiting for you.

The name is a placeholder. Session data in SwiftUI previews is illustrative. The running app starts empty.

## Requirements

- macOS 14 or later
- Xcode 15 or later (Xcode 16 recommended)
- The agent CLIs you want to launch, already installed and on your `PATH`. AgentDock does not bundle Claude Code, Codex, Cursor CLI, or Gemini CLI.

SwiftTerm is fetched by Xcode. It is pinned to **1.21.0**. Later 1.99 previews changed the embedding API, so do not let Xcode float the version.

## Build and run

1. Open `AgentDock.xcodeproj`.
2. Wait for Xcode to resolve the local package in `Packages/AgentDockCore` and SwiftTerm 1.21.0. If the issue navigator says “Missing package product AgentDockCore”, choose File > Packages > Reset Package Caches, then Resolve Package Versions.
3. Select the **AgentDock** scheme and My Mac.
4. Run.

Signing is set to ad hoc (`CODE_SIGN_IDENTITY = -`) so it can run locally without a team. If Xcode asks for a team, choose Sign to Run Locally. Leave **App Sandbox off**. A sandboxed app cannot spawn your agent CLIs inside a pseudo-terminal.

The first window has no sessions. Previews inside Xcode use sample sessions; those samples are not loaded when you launch the app.

### Click path

1. Launch AgentDock. The main window has a sidebar, grouped by folder, and a menu-bar item.
2. Click **New session**. Pick an agent that says “Ready on this Mac”, choose a folder, and name the session. **Start session** opens a tab.
3. The tab is a real terminal ([SwiftTerm](https://github.com/migueldeicaza/SwiftTerm)) running that CLI in the folder. If “Use a separate git worktree” is on and the folder is a git checkout, the CLI’s working directory is a new worktree under Application Support, on a branch named `agentdock/<name>-<id>`.
4. When the process is still running, output has been idle for 2.5 seconds, and the last visible line looks like a prompt or a question, the sidebar row and tab turn orange and breathe. The Dock badge shows how many sessions are waiting. A notification offers Approve, Deny, and Open. Approve sends Return. Deny sends Escape. AgentDock does not answer a later prompt by itself.
5. The menu-bar item lists every session. Its dot is the most urgent state (error, then waiting, then working, then done). Click a row to focus that tab. ⌘J jumps to the one that is waiting. ⌘N starts a new session. ⌘1 through ⌘9 jump to the first nine sessions while AgentDock is active.

Quit from the menu-bar panel or the app menu. Sessions are remembered in `~/Library/Application Support/AgentDock/sessions.json` and come back stopped, with a Restart button. Closing a session stops its process. A worktree it created is left on disk.

## Status detection

The heuristic lives in the `AgentDockCore` library (`StatusDetector`). It does not link AppKit.

A running process is **waiting** only when both are true:

- no visible output has arrived for 2.5 seconds (color and cursor escapes do not count)
- the last non-empty line looks like a prompt: it ends in `?`, ends in a shell glyph (`$`, `#`, `%`, `>`, `❯`, `›`, `➜`, `λ`), or contains a yes/no or “press enter” phrase

Exit code 0 is **done**. Any other exit is an **error**. Anything else while the process is alive is **working**.

Full-screen TUIs that park the cursor in the middle of the screen can hide the real prompt from this last-line check. That limit is deliberate: the detector stays a small pure function instead of a second terminal parser.

## Tests

On a Mac, from the repo root:

```sh
swift test
```

Or press ⌘U in Xcode. The Xcode test target runs the same cases against `AgentDockCore`.

24 tests cover the idle threshold, prompt shapes, ANSI stripping, the menu-bar priority order, agent lookup, the PATH handed to a GUI-launched child, worktree git arguments, and when a notification is allowed.

## What is not in this version

- Accounts, cloud sync, or bundling any agent CLI
- Auto-approving later actions. **Approve for this session** and **Always allow in this folder** send one Return for the current prompt and store nothing
- Restarting agents automatically when you reopen the app
- Screenshots of the running app. This tree was checked on Linux, which cannot build or launch a macOS app, so none were captured

## Checked on Linux, not on a Mac

`swift test` for `AgentDockCore` was run here and passed. The SwiftUI app, SwiftTerm host, Dock badge, notifications, menu-bar extra, git worktree creation, and Xcode previews were **not** compiled or run. The app sources were only parsed for syntax. Treat the Mac UI as unverified until you build it in Xcode.
