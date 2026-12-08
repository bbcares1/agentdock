import Foundation

public enum StatusText {
    public static func compactDuration(_ interval: TimeInterval) -> String {
        let seconds = max(0, Int(interval.rounded(.down)))
        if seconds < 60 {
            return "\(seconds) s"
        }
        let minutes = seconds / 60
        if minutes < 60 {
            return "\(minutes) m"
        }
        let hours = minutes / 60
        if hours < 48 {
            return "\(hours) h"
        }
        return "\(hours / 24) d"
    }

    public static func preciseDuration(_ interval: TimeInterval) -> String {
        let seconds = max(0, Int(interval.rounded(.down)))
        let minutes = seconds / 60
        let remain = seconds % 60
        if minutes <= 0 {
            return "\(remain) s"
        }
        if remain == 0 {
            return "\(minutes) m"
        }
        return "\(minutes) m \(remain) s"
    }

    public static func sidebarDetail(agent: String, status: SessionStatus, elapsed: TimeInterval, exitCode: Int32?) -> String {
        switch status {
        case .waiting:
            return "\(agent) · Waiting \(compactDuration(elapsed))"
        case .working:
            return "\(agent) · Working \(compactDuration(elapsed))"
        case .done:
            return "\(agent) · Done \(compactDuration(elapsed)) ago"
        case .error:
            if let exitCode {
                return "\(agent) · Exit code \(exitCode)"
            }
            return "\(agent) · Stopped"
        }
    }

    public static func menuDetail(agent: String, project: String, status: SessionStatus, elapsed: TimeInterval, exitCode: Int32?) -> String {
        switch status {
        case .error:
            if let exitCode {
                return "\(agent) · \(project) · exit code \(exitCode)"
            }
            return "\(agent) · \(project) · stopped"
        case .done:
            return "\(agent) · \(project) · \(compactDuration(elapsed)) ago"
        case .waiting, .working:
            return "\(agent) · \(project) · \(compactDuration(elapsed))"
        }
    }

    public static func waitingHeadline(elapsed: TimeInterval) -> String {
        "Waiting for you · \(preciseDuration(elapsed))"
    }
}

public enum ProjectName {
    public static func from(folderPath: String) -> String {
        let url = URL(fileURLWithPath: folderPath)
        let name = url.lastPathComponent
        if name.isEmpty || name == "/" {
            return folderPath.isEmpty ? "Folder" : folderPath
        }
        return name
    }
}

public enum PathDisplay {
    public static func abbreviate(_ path: String, home: String) -> String {
        guard !home.isEmpty else { return path }
        if path == home {
            return "~"
        }
        let prefix = home.hasSuffix("/") ? home : home + "/"
        if path.hasPrefix(prefix) {
            return "~/" + path.dropFirst(prefix.count)
        }
        return path
    }
}
