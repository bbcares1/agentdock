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

v0.1.0 has been built and tested on macOS (Xcode 27.2: 0 warnings, 86 tests passing).

> **v0.2 unverified.** The v0.2 features (Settings window and theme, ⌘J quick navigation,
> ⌘1–⌘9, welcome screen, permission check) were written on a Linux machine. Only
> `AgentDockCore` and its tests were compiled and run there; **the macOS app target has not
> been compiled with these changes yet.** See [v0.2 status](#v02-status-unverified).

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
(`swift run`, or Run from Xcode with the package scheme), it **turns notifications off**. The
permission screen and Settings list them as *Unavailable*. Everything else still works: status
colors, Dock badge, menu bar.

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
   PATH*. The name defaults to the folder name. The folder you last chose is remembered
   (as a plain path in `UserDefaults`; no bookmark, since the app isn't sandboxed): the sheet
   starts with it, and the folder panel opens there, or in its parent if it was deleted.
3. The session opens as a tab running the CLI in that folder. Tabs keep their terminal
   and process when you switch between them.
4. When a session is waiting, use the chips under the terminal, type a reply in the reply
   field, or click into the terminal and type as usual.
5. Shortcuts: ⌘J opens quick navigation, ⌘1–⌘9 go to a session, ⌥⌘J jumps to the next
   waiting one, ⇧⌘W closes the current session (this stops the agent), ⌘O brings the window
   forward. See [Keyboard shortcuts](#keyboard-shortcuts).
6. Menu bar: the light takes the most urgent color across all sessions (red > orange >
   blue > green), next to the number of waiting sessions. From the dropdown you can jump to a
   session, approve a waiting one, open a new session, or pause notifications for an hour.

### Keyboard shortcuts

| Shortcut | Action |
|----------|--------|
| ⌘J       | Open / close **quick navigation**: every session with its status dot, agent and shortcut |
| ⌘1 … ⌘9  | Go to the 1st … 9th session (same order as the tabs and the quick-navigation list) |
| ⌥⌘J      | Jump to the next session waiting for you (also the orange "N waiting" toolbar pill) |
| ⌘N       | New session |
| ⇧⌘W      | Close the current session (stops the agent) |
| ⌘O       | Bring the AgentDock window forward |
| ⌘,       | Settings |

Quick navigation is a floating panel styled like the menu bar dropdown. ↑ / ↓ move the
highlight, Return opens the highlighted session, Escape (or clicking elsewhere) closes it, and
clicking a row opens that session. Picking a session selects it in the main window and brings
the window forward. The list is in tab order (the order sessions were opened), so a session
keeps its number while its status changes. The first nine rows show ⌘1–⌘9; from the tenth on
there is no number shortcut.

⌘J and ⌘1–⌘9 work while the terminal has keyboard focus and while the quick-navigation panel
is open. AgentDock catches them with an in-app `NSEvent` local monitor that runs before the
menus and before the focused view (this needs no Accessibility permission). In other windows,
such as Settings, the same shortcuts go through the **Session** menu.

*Why ⌘J did nothing in v0.1:* ⌘J was "jump to the next *waiting* session". With nobody waiting
it returned without doing anything, and with one waiting session that was already selected (the
usual case, because a new session is selected when it opens) it re-selected the same session.
The menu item was always enabled and gave no feedback, so ⌘J looked broken. The terminal didn't
swallow it: SwiftTerm 1.18 doesn't override `performKeyEquivalent`. ⌘J now opens quick
navigation. The old behavior moved to ⌥⌘J, which beeps when there's nowhere to go.

### Settings

**AgentDock > Settings…** (⌘,):

- **Theme**: *Follow System*, *Light* or *Dark*. It applies instantly to every AgentDock window
  (main window, Settings, menu bar dropdown, welcome / permission screens, quick navigation)
  by setting `NSApp.appearance`, and is stored in `UserDefaults` (`appTheme` = `system` /
  `light` / `dark`; anything else reads as *Follow System*). The embedded terminal keeps its
  own dark colors.
- **Show welcome screen at launch**: off by default (see below).
- **Permissions**: the same status rows and **Go Enable** buttons as the permission screen.

### Welcome screen and permissions

At launch the main window can show, in order: **welcome** → **permission check** → sessions.

**Welcome screen** (app icon, name, tagline, **Continue**): shown on the **first launch**, and
again once if a later version changes the onboarding. After that it's only shown if you turn
on *Show welcome screen at launch* in Settings. AgentDock is a tool you reopen many times a
day, and a splash screen on every launch would just be in the way. First-run users still get
the introduction and the permission walkthrough. (`WelcomePolicy` in AgentDockCore; stored as
`welcomeCompletedVersion` and `showWelcomeAtLaunch`.)

**Permission check**: always shown right after the welcome screen. On other launches it's
skipped unless a *required* permission is missing. If it is, the screen stays up until the
permission is granted, then moves on by itself.

| Permission | Required? | Why |
|------------|-----------|-----|
| Notifications | Optional | Banners when a session waits, finishes or fails while you're elsewhere. Status colors, the Dock badge and the menu bar work without them, so declining must not lock you out of your agents. |

That is the only permission AgentDock uses. It doesn't use Accessibility / AX APIs, global
hotkeys, screen recording or Apple Events, so it doesn't ask for them. macOS may still ask
"AgentDock would like to access files in your Documents folder" (or Desktop / Downloads) when
an agent works there. That prompt comes from the agent's process, can't be checked in advance,
and isn't part of the check.

Each row shows the status: *Granted*, *Limited* (provisional / quiet delivery), *Not requested
yet*, *Denied*, or *Unavailable*. A missing permission has a **Go Enable** button. If macOS
hasn't asked yet, the button asks directly (`requestAuthorization`). Otherwise it opens System
Settings › Notifications on AgentDock's row
(`x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=<bundle id>`).
Statuses refresh when the screen appears, when AgentDock becomes active again (for example,
after you come back from System Settings), every 2 seconds while the permission screen is
shown, and with **Check Again**. With only optional permissions missing, the button reads
**Skip for Now**. A missing required permission would disable **Continue**.

When AgentDock runs unbundled (`swift run`, or Run from Xcode with the package scheme), it has
no bundle id and must not touch `UNUserNotificationCenter`. Notifications then show as
**Unavailable** with an explanation, and the check doesn't block: there's nothing the user
could do about it from inside the app.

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
    QuickNavigation.swift           ⌘1–⌘9 assignment, key -> digit, list highlight movement
    Permissions.swift               permission states, required/optional, PermissionGate
    LaunchFlow.swift                WelcomePolicy / WelcomePreferences, launch step order
    AppTheme.swift                  theme setting (UserDefaults) and appearance mapping
    LastSessionDirectory.swift      last chosen session folder + folder-panel fallback
    AgentKind.swift                 built-in agents + shell quoting / launch scripts
    DurationFormatting.swift        "1 m 12 s" style labels
    TimeSource.swift                injectable clock
  AgentDock/                        the app (SwiftUI + AppKit + SwiftTerm)
    Resources/                      menu bar template PNGs (SwiftPM resource bundle)
    App/                            @main App, scenes, menu commands, AppDelegate,
                                    KeyboardShortcutMonitor (⌘J, ⌘1–⌘9)
    Model/                          AppModel (sessions, timer, badge), SessionController,
                                    OnboardingFlow (welcome -> permissions -> main)
    Terminal/                       LocalProcessTerminalView subclass + SwiftUI host
    Services/                       AgentLocator (login-shell lookup), NotificationService,
                                    PermissionCenter, AppearanceController (theme)
    Views/                          sidebar, tabs, session detail, status bar,
                                    new-session sheet, menu bar dropdown, RootView,
                                    welcome, permissions, settings, quick-nav panel
    Preview/PreviewData.swift       DEBUG-only illustrative sessions for #Previews
Tests/AgentDockCoreTests/           XCTest unit tests for the core library
Resources/AppIcon/                  AgentDock.icns (used by make-app.sh) and the appiconset
Scripts/make-app.sh                 wraps the build into dist/AgentDock.app
```

## v0.2 status (unverified)

The v0.2 changes were written on Linux. Here is what that means:

- **`AgentDockCore` was built and tested on Linux** (Swift 6.1.2). All 118 tests pass: the 86
  from v0.1 plus 32 new ones for quick-nav shortcuts, the permission gate, the theme setting
  and the welcome / launch policy. The new core files also compile cleanly in Swift 6
  language mode.
- **The macOS app target was not compiled.** Every app file passes `swiftc -parse` (syntax
  only), but none of them was type-checked. The APIs most likely to need a fix on the first
  Xcode build:
  - `NSEvent.addLocalMonitorForEvents(matching:handler:)` with `MainActor.assumeIsolated` in
    the handler, and whether local monitors really see ⌘-keys before the menu in every case
    (they should: they run inside `sendEvent`).
  - The borderless `NSPanel` subclass (`canBecomeKey`), `NSVisualEffectView.maskImage`,
    `NSHostingView.sizingOptions = []`, and closing on `NSWindow.didResignKeyNotification`.
  - `UNUserNotificationCenter.getNotificationSettings` / `requestAuthorization` completion
    handlers, which hop back to the main actor with `Task { @MainActor in … }`.
  - `NSApp.appearance` for the theme, and whether the menu bar extra's label keeps following
    the menu bar (not the forced theme).
  - The `Settings` scene with a grouped `Form` and `.pickerStyle(.segmented)` (per-option accessibility labels);
    `.task` / `.onReceive(NotificationCenter.default.publisher(for:))` for auto-refresh.
  - The `x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=…` deep link
    (it falls back to the general Notifications pane).
- **Nothing in v0.2 has been seen on screen**, including the panel size and position, the
  welcome and permission layouts, and the Settings window size.

## Unverified / known gaps (v0.1 notes)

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
