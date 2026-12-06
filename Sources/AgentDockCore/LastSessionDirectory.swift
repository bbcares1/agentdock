import Foundation

/// The folder last picked in the New Session sheet, so the next folder panel opens there.
///
/// Stored in `UserDefaults` under `defaultsKey` as a plain absolute path. AgentDock isn't
/// sandboxed, so a path is enough; no security-scoped bookmark is needed.
///
/// The file system is never touched here: callers pass a `directoryExists` check (the app
/// uses `FileManager`), which keeps the fallback rules testable anywhere.
public struct LastSessionDirectory {
    public static let defaultsKey = "lastSessionDirectory"

    public let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// The stored path, or nil if nothing usable is stored (see `normalizedPath(_:)`).
    public var storedPath: String? {
        Self.normalizedPath(defaults.string(forKey: Self.defaultsKey))
    }

    /// Remembers `url` (a folder the user just chose). Non-file URLs are ignored.
    public func save(_ url: URL) {
        guard url.isFileURL, let path = Self.normalizedPath(url.path) else { return }
        defaults.set(path, forKey: Self.defaultsKey)
    }

    /// Where the folder panel should open; nil means "use the system default".
    public func panelStartDirectory(directoryExists: (String) -> Bool) -> URL? {
        Self.panelStartDirectory(storedPath: defaults.string(forKey: Self.defaultsKey), directoryExists: directoryExists)
    }

    /// The remembered folder itself, only if it still exists as a directory (no fallback).
    public func existingFolder(directoryExists: (String) -> Bool) -> URL? {
        Self.existingFolder(storedPath: defaults.string(forKey: Self.defaultsKey), directoryExists: directoryExists)
    }

    // MARK: - Pure rules

    /// The remembered folder if it is a directory, else its immediate parent if that is a
    /// directory, else nil. A stored path that is a regular file counts as missing.
    public static func panelStartDirectory(storedPath: String?, directoryExists: (String) -> Bool) -> URL? {
        guard let path = normalizedPath(storedPath) else { return nil }
        if directoryExists(path) {
            return directoryURL(path)
        }
        guard let parent = parentPath(of: path), directoryExists(parent) else { return nil }
        return directoryURL(parent)
    }

    public static func existingFolder(storedPath: String?, directoryExists: (String) -> Bool) -> URL? {
        guard let path = normalizedPath(storedPath), directoryExists(path) else { return nil }
        return directoryURL(path)
    }

    /// Turns a stored value into a clean absolute path, or nil for nil / empty / garbage.
    ///
    /// Accepts an absolute path or a `file://` URL string. Relative paths, other URL schemes
    /// and values containing NUL are rejected. `.`/`..` segments and trailing slashes are
    /// removed (`/` stays `/`).
    public static func normalizedPath(_ stored: String?) -> String? {
        guard let stored, !stored.contains("\0") else { return nil }
        var path = stored
        if stored.hasPrefix("file:") {
            guard let url = URL(string: stored), url.isFileURL else { return nil }
            path = url.path
        }
        guard path.hasPrefix("/") else { return nil }
        // Purely lexical (NSString.standardizingPath may hit the file system on macOS).
        var components: [Substring] = []
        for component in path.split(separator: "/", omittingEmptySubsequences: true) {
            switch component {
            case ".": continue
            case "..": _ = components.popLast()
            default: components.append(component)
            }
        }
        return "/" + components.joined(separator: "/")
    }

    /// Immediate parent of a normalized absolute path; nil for `/`.
    private static func parentPath(of path: String) -> String? {
        guard path != "/", let slash = path.lastIndex(of: "/") else { return nil }
        return slash == path.startIndex ? "/" : String(path[..<slash])
    }

    private static func directoryURL(_ path: String) -> URL {
        URL(fileURLWithPath: path, isDirectory: true)
    }
}
