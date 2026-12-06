import Foundation

/// Compact duration labels used across the UI ("12 s", "4 m", "1 m 12 s", "2 h 5 m").
public enum DurationFormatting {
    /// Coarse label for lists: "now", "12 s", "4 m", "2 h", "3 d".
    public static func compact(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        switch total {
        case 0..<5: return "now"
        case 5..<60: return "\(total) s"
        case 60..<3_600: return "\(total / 60) m"
        case 3_600..<86_400: return "\(total / 3_600) h"
        default: return "\(total / 86_400) d"
        }
    }

    /// Precise label for the waiting banner: "8 s", "1 m 12 s", "2 h 5 m".
    public static func precise(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let hours = total / 3_600
        let minutes = (total % 3_600) / 60
        let secs = total % 60
        if hours > 0 {
            return minutes > 0 ? "\(hours) h \(minutes) m" : "\(hours) h"
        }
        if minutes > 0 {
            return secs > 0 ? "\(minutes) m \(secs) s" : "\(minutes) m"
        }
        return "\(secs) s"
    }
}
