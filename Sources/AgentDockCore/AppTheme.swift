import Foundation

/// The user's theme choice in Settings: follow macOS, or force light / dark for every window.
///
/// Stored in `UserDefaults` under `defaultsKey` as the raw value. A missing or unrecognized
/// value reads as `.system`, so a corrupted preference can never leave the app unusable.
public enum AppTheme: String, CaseIterable, Identifiable, Sendable {
    case system
    case light
    case dark

    /// `UserDefaults` key (also used by `@AppStorage` in the Settings window).
    public static let defaultsKey = "appTheme"

    /// Used when nothing (or garbage) is stored.
    public static let fallback: AppTheme = .system

    public var id: String { rawValue }

    /// Decodes a stored value; nil or unknown strings give `fallback`.
    public init(storedValue: String?) {
        self = storedValue.flatMap(AppTheme.init(rawValue:)) ?? Self.fallback
    }

    public var displayName: String {
        switch self {
        case .system: return "Follow System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    /// What the app layer should apply (`NSApp.appearance`).
    public var appearance: ThemeAppearance {
        switch self {
        case .system: return .followSystem
        case .light: return .light
        case .dark: return .dark
        }
    }

    public static func load(from defaults: UserDefaults) -> AppTheme {
        AppTheme(storedValue: defaults.string(forKey: defaultsKey))
    }

    public func save(to defaults: UserDefaults) {
        defaults.set(rawValue, forKey: Self.defaultsKey)
    }
}

/// Platform-neutral appearance. The app maps it to `NSAppearance`:
/// `.followSystem` -> nil, `.light` -> `.aqua`, `.dark` -> `.darkAqua`.
public enum ThemeAppearance: Equatable, Sendable {
    case followSystem
    case light
    case dark
}
