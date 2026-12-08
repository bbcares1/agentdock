<p align="center">
  <img src="Resources/AppIcon/AppIcon.appiconset/icon_256x256.png" width="144" alt="AgentDock 应用图标">
</p>

<h1 align="center">AgentDock</h1>

<p align="center"><a href="README.md">English</a> · <strong>简体中文</strong></p>

<p align="center">在一个 Mac 窗口里运行多个终端编程助手，并在需要你处理时收到通知。</p>

<p align="center"><a href="https://github.com/bbcares1/agentdock/releases/latest"><strong>下载 macOS 版</strong></a></p>

## 安装

下载版适用于搭载 Apple 芯片的 Mac，系统需为 macOS 14 Sonoma 或更高版本。

1. 从 [Releases](https://github.com/bbcares1/agentdock/releases/latest) 下载 macOS ZIP。
2. 解压后，把 `AgentDock.app` 移到「应用程序」，再从那里打开。更新前请先退出 AgentDock，再替换旧版本。
3. 在终端里安装并配置至少一个受支持的 CLI。AgentDock 支持 Claude Code（`claude`）、Codex（`codex`）、Cursor CLI（`cursor-agent`）和 Gemini CLI（`gemini`）。

下载版使用临时签名，尚未通过 Apple 公证。如果首次打开时出现系统提示，可参考 [Apple 的 macOS 指南](https://support.apple.com/zh-cn/102445)。

## 使用 AgentDock

1. 点击 **New Session…**，选择一个助手和项目文件夹，然后启动会话。
2. 通过标签页、侧边栏或菜单栏里的 AgentDock 图标切换会话。橙色表示会话正在等你输入，直接在内置终端回复即可。
3. 如果希望离开主窗口时收到等待输入、任务完成或失败的提醒，可在首次设置或 **AgentDock → Settings…** 中点击 **Open Notification Settings**，开启「允许通知」和桌面提醒。点击通知即可回到对应会话。

## 快捷键

| 快捷键 | 操作 |
| --- | --- |
| ⌘N | 新建会话 |
| ⌘J | 打开快速导航 |
| ⌘1–⌘9 | 切换到前九个会话 |
| ⌥⌘J | 跳到下一个等待输入的会话 |
| ⇧⌘W | 关闭当前会话并停止对应助手 |
| ⌘O | 将主窗口切到前台 |
| ⌘, | 打开设置 |
