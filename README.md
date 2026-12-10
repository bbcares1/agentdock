<p align="center">
  <img src="Resources/AppIcon.xcassets/AppIcon.appiconset/icon_256x256.png" width="144" alt="AgentDock icon">
</p>

<p align="center">
  <a href="LICENSE">
    <img src="https://img.shields.io/badge/License-MIT-yellow.svg" alt="License: MIT">
  </a>
</p>

<h1 align="center">AgentDock</h1>

<p align="center"><strong>English</strong> · <a href="README.zh-CN.md">简体中文</a></p>

<p align="center">Run your terminal coding agents in one Mac window and get a notification when they need you.</p>

<p align="center"><a href="https://github.com/bbcares1/agentdock/releases/latest"><strong>Download for macOS</strong></a></p>

## Install

The download requires macOS 14 Sonoma or later and an Apple silicon Mac.

1. Download the macOS ZIP from [Releases](https://github.com/bbcares1/agentdock/releases/latest).
2. Unzip it, move `AgentDock.app` to **Applications**, and open it from there. If you're updating, quit AgentDock before replacing the old copy.
3. Set up at least one supported CLI in your terminal, such as Claude Code (`claude`), Codex (`codex`), or OpenCode (`opencode`).

The download is ad-hoc signed and has no Apple notarization. For first-launch prompts, see [Apple's macOS instructions](https://support.apple.com/en-us/102445).

## Use AgentDock

1. Click **New Session…** to check which agent commands your login shell can find. Choose an agent marked **Available** and a project folder, then start the session.
2. Switch between sessions with the tabs, the sidebar, or the AgentDock menu bar icon. Orange sessions are waiting for your input. Reply directly in the embedded terminal.
3. Click **Notifications** during setup or under **AgentDock → Settings…**. Turn on **Allow Notifications** and desktop alerts in System Settings. AgentDock refreshes the permission status when you return. Click a notification to return to its session.

## Run from source

Open `AgentDock.xcodeproj` in Xcode 16 or later. Select **AgentDock App → My Mac** and press ⌘R to run the app with macOS notifications. From the terminal, `Scripts/make-app.sh` builds the app at `dist/AgentDock.app`.

## Keyboard shortcuts

| Shortcut | Action |
| --- | --- |
| ⌘N | New session |
| ⌘J | Open quick navigation |
| ⌘1–⌘9 | Switch to one of the first nine sessions |
| ⌥⌘J | Jump to the next waiting session |
| ⇧⌘W | Close the current session and stop its agent |
| ⌘O | Bring the main window forward |
| ⌘, | Open Settings |
