# AgentDock

> Placeholder name. A native macOS app for running several terminal coding agents at once
> and seeing, in one window, which one is working and which one is waiting for you.

AgentDock hosts Claude Code, Codex, Cursor CLI and Gemini CLI sessions as tabs, each in a
real embedded terminal ([SwiftTerm](https://github.com/migueldeicaza/SwiftTerm)). It watches
each terminal's output and colors the session:

| Color  | Meaning                                                            |
|--------|--------------------------------------------------------------------|
| blue   | **working**: output is streaming                                   |
| orange | **waiting for you**: a question or approval dialog is on screen    |
| green  | **idle**: at its prompt and hasn't done a task yet (e.g. just started) |
| green  | **done**: finished a task (≥ 3 s of work) and is back at its prompt, or exited with 0 |
| red    | **error**: the agent exited non-zero or was killed                 |

When a session starts waiting, its tab and sidebar row pulse orange and the Dock icon shows a
badge with the number of waiting sessions.

macOS notifications are sent for **waiting**, **done** and **error** (never for working or
idle), and only while you are not in AgentDock's main window. The title is the project folder
and the body says which agent and what happened, e.g. *test — Claude Code is waiting for your
reply*, *Claude Code is done*, *Claude Code stopped with an error (exit code 1)*. A session that
leaves "waiting" and comes back within 3 s (the CLI repainting after a focus change) is not
notified twice. Notifications need the `.app` bundle from `Scripts/make-app.sh`; a bare
`swift run` / Xcode executable has no bundle id and shows none. A menu bar extra shows the
AgentDock template icon (it follows the light or dark menu bar), a dot in the most urgent
status color, and the number of sessions waiting for you. Its dropdown lists every session
under **Needs you / Running / Finished** and jumps to a session when you click it.

AgentDock never approves anything on its own. You answer in the CLI itself; the **Approve ⏎**
and **Deny ⎋** buttons (in the menu bar and the notification) only send a Return or Escape
keystroke to that terminal when you click them.

Inspired by the idea behind [AgentDE](https://github.com/AgentDE/agentde). It shares no code
and no branding with it. UI follows the design mock in Figma:
<https://www.figma.com/design/n9rCaXetqBZ7c9ST8KGuHd>.

**No screenshots yet.** This first version was written on a Linux machine without Xcode, so
it hasn't been run. See [Unverified / known gaps](#unverified--known-gaps).

## Requirements

- macOS 14 Sonoma or later
- Xcode 15 or later (Swift 5.9+)
- The agent CLIs you want to use, installed and on the `PATH` of your login shell
  (`claude`, `codex`, `cursor-agent`, `gemini`)

## Build and run

### In Xcode

1. `open Package.swift` (or File > Open… and pick the folder).
2. Wait for Swift Package Manager to fetch SwiftTerm.
3. Pick the **AgentDock** scheme and **My Mac** as the destination.
4. Run (⌘R).

Run the tests with the **AgentDock-Package** scheme (or the AgentDockCore tests) and ⌘U.

### From the command line

```sh
swift build                 # debug build
swift run AgentDock         # launches the app (Dock icon + window + menu bar extra)
swift test                  # runs the AgentDockCore unit tests
```

### Getting a proper `.app` (needed for notifications)

A SwiftPM executable isn't an app bundle and has no bundle identifier, and macOS
notifications (`UNUserNotificationCenter`) need one. When AgentDock runs as a bare executable
(`swift run`, or Run from Xcode with the package scheme), it **turns notifications off without
any message**. Everything else still works: status colors, Dock badge, menu bar.

To get notifications, wrap the build in a minimal app bundle:

```sh
Scripts/make-app.sh                                 # -> dist/AgentDock.app (release, ad-hoc signed)
BUNDLE_ID=com.yourname.agentdock Scripts/make-app.sh
open dist/AgentDock.app
```

The script runs `swift build -c release`, copies the binary, `Resources/AppIcon/AgentDock.icns`,
and any SwiftPM resource bundles into `AgentDock.app/Contents`, writes an `Info.plist`
(bundle id, `CFBundleIconFile` = `AgentDock`, `LSMinimumSystemVersion` 14.0) and ad-hoc signs
it with `codesign --sign -`. Finder and the Dock use that `.icns`. There is no compiled asset
catalog: SwiftPM does not build `.appiconset`s, and a `CFBundleIconName` with no `Assets.car`
can hide `CFBundleIconFile` on recent macOS, so the script sets only `CFBundleIconFile`.
The source sizes live in `Resources/AppIcon/AppIcon.appiconset` if the `.icns` is regenerated.

The menu bar mark is not part of the `.icns`. It is an 18×18 pt template image
(`Sources/AgentDock/Resources/MenuBarIcon18.png` and `MenuBarIcon36.png`) packed into the
`AgentDock_AgentDock` resource bundle. The script already copies every `*.bundle` next to the
binary into `Contents/Resources`, and the app loads it with `Bundle.module`, sets
`isTemplate`, and draws it with SwiftUI's template rendering mode so it inverts on a dark
menu bar. The colored status dot and the waiting count are still drawn beside it. On first
use, macOS asks for permission to show notifications.

## Using it

1. Launch it. The window starts empty, with a **New Session…** button. The app never shows
   sample sessions.
2. **New session** (⌘N, the `+` in the tab bar, or the sidebar button): pick an agent, choose a
   folder, and name the session. Agents your login shell can't find show *Not found on your
   PATH*. The name defaults to the folder name.
3. The session opens as a tab running the CLI in that folder. Tabs keep their terminal
   and process when you switch between them.
4. When a session is waiting, use the chips under the terminal, type a reply in the reply
   field, or click into the terminal and type as usual.
5. Shortcuts: ⌘1–⌘9 select a session, ⌘J jumps to the next waiting one, ⇧⌘W closes the
   current session (this stops the agent), ⌘O brings the window forward.
6. Menu bar: the light takes the most urgent color across all sessions (red > orange >
   blue > green), next to the number of waiting sessions. From the dropdown you can jump to a
   session, approve a waiting one, open a new session, or pause notifications for an hour.

### How agents are launched

Each session runs in your login shell, as a login and interactive shell, so `PATH` (Homebrew,
nvm, aliases from `~/.zshrc`) matches your own terminal:

```sh
$SHELL -l -i -c "cd '/path/to/project' && claude"
```

`exec` is deliberately left out, so an alias such as `claude` still works. The session's exit
status is the shell's, which is the agent's.

Availability in the New Session sheet comes from running `command -v <binary>` through the
same kind of shell, in the background, with a 10-second timeout.

## How status detection works

All the detection logic lives in the **`AgentDockCore`** library target. It's pure Foundation,
with no AppKit or SwiftTerm, and the clock is injected (`TimeSource`, with `ManualTimeSource`
for tests).

- Every chunk of PTY output goes to `StatusDetector.ingest(_:)`. The detector records when the
  last output arrived and keeps a tail of the output with escape codes removed (`ANSIStripper`
  handles CSI, OSC, DCS, charset and C1 sequences, including ones split across chunks; cursor
  movements that change rows become line breaks).
- Twice a second the app calls `evaluate(screenLines:)`. It passes a snapshot of the rows
  visible in the terminal, which is more reliable for full-screen TUIs than the raw stream.
- The detector checks these rules in order:
  1. If the process exited, the status is **done** (exit 0) or **error** (non-zero, killed by a
     signal, or unknown). This status is final. SwiftTerm reports the raw `waitpid` status, and
     `ExitStatus` decodes it.
  2. If there was output within the last `waitingQuietThreshold` seconds (default **1.5 s**),
     the status is **working**. Only output with visible characters counts: invisible control
     sequences (such as Claude Code's terminal-title spinner while it waits for your answer)
     don't, and neither does output in the first second after the terminal is resized (the
     agent repainting its screen) or in the half second after you press a key (your echo).
  3. If a *busy* rule matches the bottom lines, such as `esc to interrupt`, the status is
     **working**.
  4. If an *input box* rule matches (`? for shortcuts`, `Type your message`, `⏎ send`), the
     agent's empty input box is open, so the status is **idle**: ready for your next instruction.
  5. If a *waiting* rule matches the bottom lines, the status is **waiting**. The matching line
     appears in the notification.
  6. If an *input prompt* rule matches (a line starting with `❯ › » >`, even inside a `│` box,
     or a bottom line ending in `$ % # ❯ >`), the status is **idle**.
  7. If output has been quiet for `idleQuietThreshold` seconds (default **30 s**), the status is
     **idle**.
  8. Otherwise the status is **working**, treated as a short pause.
- The built-in waiting rules (`PromptRule.defaultWaitingRules`) are questions and approval
  dialogs: `Do you want to …`, `Would you like to …`, `(y/n)`, `[Y/n]`, `(yes/no)`, `Approve`,
  `Allow once/always/command…`, `Press Enter`, `Waiting for approval/confirmation`, a numbered
  menu with the cursor on an option (`❯ 1. Yes`), and a question mark at the end of one of the
  last few lines. Each rule only looks at the last *N* lines that have content.

### Tuning

These settings are read from `UserDefaults` when a session is created. The defaults domain is
the bundle id for the `.app` (default `dev.local.agentdock`), or `AgentDock` when running
via `swift run`.

```sh
defaults write dev.local.agentdock waitingQuietSeconds -float 2.5
defaults write dev.local.agentdock idleQuietSeconds -float 60
defaults write dev.local.agentdock extraWaitingPatterns -array 'Continue\?' 'Select an option'
```

`extraWaitingPatterns` are case-insensitive `NSRegularExpression` patterns, checked against
the last 6 lines that have content. To change the built-in rules, edit
`Sources/AgentDockCore/PromptRule.swift` and add a test in
`Tests/AgentDockCoreTests/StatusDetectorTests.swift`.

## Project layout

```
Package.swift                       SwiftPM manifest (macOS 14, tools 5.9)
Sources/
  AgentDockCore/                    pure, testable logic (no AppKit / SwiftTerm)
    StatusDetector.swift            status state machine + UTF-8 chunk handling
    PromptRule.swift                waiting / busy regex heuristics
    ANSIStripper.swift              escape-sequence stripper + line cleanup
    ExitStatus.swift                waitpid status decoding
    SessionStatus.swift             status enum, urgency, StatusSummary (counts, badge)
    AgentKind.swift                 built-in agents + shell quoting / launch scripts
    DurationFormatting.swift        "1 m 12 s" style labels
    TimeSource.swift                injectable clock
  AgentDock/                        the app (SwiftUI + AppKit + SwiftTerm)
    Resources/                      menu bar template PNGs (SwiftPM resource bundle)
    App/                            @main App, scenes, menu commands, AppDelegate
    Model/                          AppModel (sessions, timer, badge), SessionController
    Terminal/                       LocalProcessTerminalView subclass + SwiftUI host
    Services/                       AgentLocator (login-shell lookup), NotificationService
    Views/                          sidebar, tabs, session detail, status bar,
                                    new-session sheet, menu bar dropdown
    Preview/PreviewData.swift       DEBUG-only illustrative sessions for #Previews
Tests/AgentDockCoreTests/           XCTest unit tests for the core library
Resources/AppIcon/                  AgentDock.icns (used by make-app.sh) and the appiconset
Scripts/make-app.sh                 wraps the build into dist/AgentDock.app
```

## Unverified / known gaps

Read this before trusting v1.

- **The app target has never been compiled.** It was written on Linux with no Xcode and no
  macOS SDK. I checked the SwiftUI, AppKit and UserNotifications APIs by hand. I checked the
  SwiftTerm APIs against SwiftTerm's source at tags v1.10.0 and v1.18.0 (`dataReceived(slice:)`,
  `processTerminated(_:exitCode:)`, `startProcess(executable:args:environment:execName:)`,
  `send(txt:)`, `terminate()`, `getTerminal().getLine(row:)`, `font`,
  `nativeBackgroundColor`). Expect a few compile errors or concurrency warnings on the first
  Xcode build, most likely around actor isolation.
- **`AgentDockCore` and its 71 tests were compiled and run**, with Swift 5.10.1 on Linux, and all
  pass. They haven't been run on macOS yet.
- **The SwiftTerm version is capped at `1.10.0 ..< 1.19.0`.** SwiftTerm 1.19 and later need
  swift-tools-version 6.0 or newer (Xcode 16+), and 1.99 needs 6.2. The cap keeps Xcode 15
  working. On a newer Xcode you can raise it, but check the API list above first.
- **Nothing has been seen on screen.** That includes the layout, the pulse animation, the
  menu bar label (template icon, status dot, and the waiting count), whether `MenuBarExtra` closes
  after *Jump to*, and keyboard focus moving into the terminal when you switch tabs.
- **The heuristics weren't tuned against real agents.** The patterns are guesses based on what
  these CLIs usually print. Known weak spots:
  - The status can briefly turn blue while you type at a prompt, because your keystrokes echo
    back as output.
  - A long silent step with a `>` or `?` near the bottom of the screen can look like
    waiting.
  - A prompt the rules don't recognize turns green (idle) after 30 s instead of orange.
- **Quick replies are generic.** Return accepts whichever option is highlighted and Escape
  cancels. That fits Claude Code's permission dialogs and most TUIs. *Always allow* and
  *Approve for this session* from the mock aren't implemented, because they're specific to
  each agent.
- **Notifications** only work from an app bundle (`Scripts/make-app.sh`), and the bundle is
  only ad-hoc signed. The notification Approve and Deny buttons run in the background, so
  their keystrokes reach the terminal even when AgentDock isn't frontmost.
- The **git worktree** option in the New Session sheet is shown but turned off, because it
  isn't implemented yet.
- **Sessions don't persist.** Quitting AgentDock terminates every agent, and nothing is
  restored on the next launch. You can't rename a session after creating it yet.
- **fish** as a login shell is untested. The launch and lookup scripts use POSIX `sh` syntax,
  which zsh and bash accept.
- The app doesn't use the App Sandbox. An embedded terminal that runs your tools can't work
  inside the sandbox.
