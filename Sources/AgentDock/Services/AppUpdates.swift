import Foundation
import Observation

@MainActor
@Observable
final class AppUpdates {
    let installedVersion: String?
    private(set) var availableRelease: AgentDockRelease?
    private(set) var isReminderDismissed = false

    init(installedVersion: String? = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) {
        self.installedVersion = installedVersion
    }

    func checkAtLaunch() async {
        guard let installedVersion else { return }
        let endpoint = URL(string: "https://api.github.com/repos/bbcares1/agentdock/releases/latest")!
        var request = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("AgentDock", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let release = try? JSONDecoder().decode(AgentDockRelease.self, from: data),
              release.isNewer(than: installedVersion) else { return }
        availableRelease = release
    }

    func dismissReminder() {
        isReminderDismissed = true
    }
}

struct AgentDockRelease: Decodable {
    let tag: String
    let draft: Bool
    let prerelease: Bool

    private enum CodingKeys: String, CodingKey {
        case tag = "tag_name"
        case draft, prerelease
    }

    var version: String {
        tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
    }

    var url: URL {
        URL(string: "https://github.com/bbcares1/agentdock/releases/tag")!.appendingPathComponent(tag)
    }

    func isNewer(than installedVersion: String) -> Bool {
        guard !draft, !prerelease,
              let current = Self.versionComponents(installedVersion),
              let latest = Self.versionComponents(version) else { return false }
        return current.lexicographicallyPrecedes(latest)
    }

    private static func versionComponents(_ version: String) -> [Int]? {
        let parts = version.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3, version.allSatisfy({ $0 == "." || ($0.isASCII && $0.isNumber) }) else {
            return nil
        }
        let numbers = parts.compactMap { Int($0) }
        return numbers.count == 3 ? numbers : nil
    }
}
