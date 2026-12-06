import XCTest
@testable import AgentDockCore

/// A throwaway `UserDefaults` suite per test, removed afterwards.
class DefaultsTestCase: XCTestCase {
    private(set) var suiteName = ""
    private(set) var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "AgentDockCoreTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        super.tearDown()
    }
}

final class AppThemeTests: DefaultsTestCase {
    func testRawValueRoundTrip() {
        for theme in AppTheme.allCases {
            XCTAssertEqual(AppTheme(rawValue: theme.rawValue), theme)
            XCTAssertEqual(AppTheme(storedValue: theme.rawValue), theme)
        }
        XCTAssertEqual(AppTheme.allCases, [.system, .light, .dark])
    }

    func testDefaultWhenMissingOrGarbage() {
        XCTAssertEqual(AppTheme(storedValue: nil), .system)
        XCTAssertEqual(AppTheme(storedValue: ""), .system)
        XCTAssertEqual(AppTheme(storedValue: "purple"), .system)
        XCTAssertEqual(AppTheme(storedValue: "Dark"), .system, "raw values are case-sensitive")
        XCTAssertEqual(AppTheme.load(from: defaults), .system)

        defaults.set("not-a-theme", forKey: AppTheme.defaultsKey)
        XCTAssertEqual(AppTheme.load(from: defaults), .system)
        defaults.set(42, forKey: AppTheme.defaultsKey)
        XCTAssertEqual(AppTheme.load(from: defaults), .system)
    }

    func testPersistence() {
        AppTheme.dark.save(to: defaults)
        XCTAssertEqual(defaults.string(forKey: AppTheme.defaultsKey), "dark")
        XCTAssertEqual(AppTheme.load(from: defaults), .dark)
        AppTheme.light.save(to: defaults)
        XCTAssertEqual(AppTheme.load(from: defaults), .light)
        AppTheme.system.save(to: defaults)
        XCTAssertEqual(AppTheme.load(from: defaults), .system)
    }

    func testAppearanceMapping() {
        XCTAssertEqual(AppTheme.system.appearance, .followSystem)
        XCTAssertEqual(AppTheme.light.appearance, .light)
        XCTAssertEqual(AppTheme.dark.appearance, .dark)
    }

    func testDisplayNames() {
        XCTAssertEqual(AppTheme.allCases.map(\.displayName), ["Follow System", "Light", "Dark"])
    }
}

final class QuickNavShortcutTests: XCTestCase {
    func testFirstNineGetNumbers() {
        XCTAssertEqual((0..<9).map { QuickNavShortcuts.digit(forIndex: $0) }, (1...9).map { Optional($0) })
        XCTAssertEqual(QuickNavShortcuts.label(forIndex: 0), "⌘1")
        XCTAssertEqual(QuickNavShortcuts.label(forIndex: 8), "⌘9")
    }

    func testNoShortcutBeyondNinthOrNegative() {
        XCTAssertNil(QuickNavShortcuts.digit(forIndex: 9))
        XCTAssertNil(QuickNavShortcuts.digit(forIndex: 42))
        XCTAssertNil(QuickNavShortcuts.digit(forIndex: -1))
        XCTAssertNil(QuickNavShortcuts.label(forIndex: 9))
    }

    func testEntriesKeepOrderAndAssignShortcuts() {
        let names = (1...11).map { "s\($0)" }
        let entries = QuickNavShortcuts.entries(for: names)
        XCTAssertEqual(entries.map(\.item), names)
        XCTAssertEqual(entries.map(\.index), Array(0..<11))
        XCTAssertEqual(entries[0].shortcutLabel, "⌘1")
        XCTAssertEqual(entries[8].shortcutLabel, "⌘9")
        XCTAssertEqual(entries[8].shortcutDigit, 9)
        XCTAssertNil(entries[9].shortcutLabel)
        XCTAssertNil(entries[10].shortcutDigit)
        XCTAssertTrue(QuickNavShortcuts.entries(for: [String]()).isEmpty)
    }

    func testDigitToIndex() {
        XCTAssertEqual(QuickNavShortcuts.index(forDigit: 1), 0)
        XCTAssertEqual(QuickNavShortcuts.index(forDigit: 9), 8)
        XCTAssertNil(QuickNavShortcuts.index(forDigit: 0))
        XCTAssertNil(QuickNavShortcuts.index(forDigit: 10))
    }

    func testDigitToIndexRespectsOpenSessions() {
        XCTAssertEqual(QuickNavShortcuts.index(forDigit: 3, itemCount: 3), 2)
        XCTAssertNil(QuickNavShortcuts.index(forDigit: 4, itemCount: 3))
        XCTAssertNil(QuickNavShortcuts.index(forDigit: 1, itemCount: 0))
        XCTAssertEqual(QuickNavShortcuts.index(forDigit: 9, itemCount: 20), 8)
    }

    func testKeyDigitFromCharacters() {
        XCTAssertEqual(QuickNavShortcuts.digit(forKeyCharacters: "1", keyCode: 18), 1)
        XCTAssertEqual(QuickNavShortcuts.digit(forKeyCharacters: "9", keyCode: 25), 9)
        // Keypad digits have other key codes but the same characters.
        XCTAssertEqual(QuickNavShortcuts.digit(forKeyCharacters: "5", keyCode: 87), 5)
        XCTAssertNil(QuickNavShortcuts.digit(forKeyCharacters: "0", keyCode: 29))
        XCTAssertNil(QuickNavShortcuts.digit(forKeyCharacters: "j", keyCode: 38))
        XCTAssertNil(QuickNavShortcuts.digit(forKeyCharacters: "12", keyCode: 0))
    }

    func testKeyDigitFallsBackToKeyPosition() {
        // AZERTY: the "1" key types "&" without Shift.
        XCTAssertEqual(QuickNavShortcuts.digit(forKeyCharacters: "&", keyCode: 18), 1)
        XCTAssertEqual(QuickNavShortcuts.digit(forKeyCharacters: "ç", keyCode: 25), 9)
        XCTAssertEqual(QuickNavShortcuts.digit(forKeyCharacters: nil, keyCode: 23), 5)
        XCTAssertEqual(QuickNavShortcuts.digit(forKeyCharacters: nil, keyCode: 22), 6)
        XCTAssertNil(QuickNavShortcuts.digit(forKeyCharacters: "a", keyCode: 0))
        XCTAssertEqual(Set(QuickNavShortcuts.digitKeyCodes.values), Set(1...9))
    }
}

final class QuickNavSelectionTests: XCTestCase {
    func testInitialIndex() {
        XCTAssertEqual(QuickNavSelection.initialIndex(selectedIndex: 2, count: 5), 2)
        XCTAssertEqual(QuickNavSelection.initialIndex(selectedIndex: nil, count: 5), 0)
        XCTAssertEqual(QuickNavSelection.initialIndex(selectedIndex: 7, count: 5), 0)
        XCTAssertNil(QuickNavSelection.initialIndex(selectedIndex: nil, count: 0))
    }

    func testMoveWraps() {
        XCTAssertEqual(QuickNavSelection.moved(from: 0, by: 1, count: 3), 1)
        XCTAssertEqual(QuickNavSelection.moved(from: 2, by: 1, count: 3), 0)
        XCTAssertEqual(QuickNavSelection.moved(from: 0, by: -1, count: 3), 2)
        XCTAssertEqual(QuickNavSelection.moved(from: 1, by: -4, count: 3), 0)
        XCTAssertEqual(QuickNavSelection.moved(from: nil, by: 1, count: 3), 0)
        XCTAssertEqual(QuickNavSelection.moved(from: nil, by: -1, count: 3), 2)
        XCTAssertNil(QuickNavSelection.moved(from: 0, by: 1, count: 0))
    }

    func testClamp() {
        XCTAssertEqual(QuickNavSelection.clamped(4, count: 3), 2)
        XCTAssertEqual(QuickNavSelection.clamped(-1, count: 3), 0)
        XCTAssertEqual(QuickNavSelection.clamped(nil, count: 3), 0)
        XCTAssertNil(QuickNavSelection.clamped(1, count: 0))
    }
}

final class PermissionGateTests: XCTestCase {
    private func status(_ id: String, _ requirement: PermissionRequirement, _ state: PermissionState) -> PermissionStatus<String> {
        PermissionStatus(id: id, requirement: requirement, state: state)
    }

    func testRequiredBlockingStates() {
        for state in [PermissionState.checking, .notDetermined, .denied] {
            let gate = PermissionGate.evaluate([status("a", .required, state)])
            XCTAssertFalse(gate.canEnterMainUI, "\(state) should block")
            XCTAssertEqual(gate.blocking, ["a"])
        }
    }

    func testRequiredNonBlockingStates() {
        for state in [PermissionState.granted, .limited, .unavailable] {
            let gate = PermissionGate.evaluate([status("a", .required, state)])
            XCTAssertTrue(gate.canEnterMainUI, "\(state) should not block")
            XCTAssertTrue(gate.blocking.isEmpty)
        }
    }

    func testOptionalNeverBlocks() {
        for state in PermissionState.allCases {
            let gate = PermissionGate.evaluate([status("n", .optional, state)])
            XCTAssertTrue(gate.canEnterMainUI)
        }
        let gate = PermissionGate.evaluate([status("n", .optional, .denied)])
        XCTAssertEqual(gate.recommended, ["n"])
        XCTAssertFalse(gate.isFullySatisfied)
    }

    func testOptionalRecommendedOnlyWhenFixable() {
        XCTAssertEqual(PermissionGate.evaluate([status("n", .optional, .notDetermined)]).recommended, ["n"])
        XCTAssertEqual(PermissionGate.evaluate([status("n", .optional, .limited)]).recommended, ["n"])
        XCTAssertTrue(PermissionGate.evaluate([status("n", .optional, .granted)]).isFullySatisfied)
        XCTAssertTrue(PermissionGate.evaluate([status("n", .optional, .unavailable)]).recommended.isEmpty)
        XCTAssertTrue(PermissionGate.evaluate([status("n", .optional, .checking)]).recommended.isEmpty)
    }

    func testMixedKeepsInputOrder() {
        let gate = PermissionGate.evaluate([
            status("b", .required, .denied),
            status("x", .optional, .notDetermined),
            status("a", .required, .notDetermined),
            status("c", .required, .granted),
            status("y", .optional, .granted)
        ])
        XCTAssertFalse(gate.canEnterMainUI)
        XCTAssertEqual(gate.blocking, ["b", "a"])
        XCTAssertEqual(gate.recommended, ["x"])
    }

    func testEmptyIsSatisfied() {
        let gate = PermissionGate.evaluate([PermissionStatus<String>]())
        XCTAssertTrue(gate.canEnterMainUI)
        XCTAssertTrue(gate.isFullySatisfied)
    }

    func testActions() {
        XCTAssertEqual(PermissionState.notDetermined.action, .request)
        XCTAssertEqual(PermissionState.denied.action, .openSystemSettings)
        XCTAssertEqual(PermissionState.limited.action, .openSystemSettings)
        XCTAssertEqual(PermissionState.granted.action, .none)
        XCTAssertEqual(PermissionState.unavailable.action, .none)
        XCTAssertEqual(PermissionState.checking.action, .none)
    }

    func testAppPermissions() {
        XCTAssertEqual(AppPermission.allCases, [.notifications])
        XCTAssertEqual(AppPermission.notifications.requirement, .optional)
        let urls = AppPermission.notifications.systemSettingsURLs(bundleIdentifier: "dev.local.agentdock")
        XCTAssertEqual(urls.first, "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=dev.local.agentdock")
        XCTAssertEqual(urls.count, 3)
        let unbundled = AppPermission.notifications.systemSettingsURLs(bundleIdentifier: nil)
        XCTAssertEqual(unbundled.first, "x-apple.systempreferences:com.apple.Notifications-Settings.extension")
        XCTAssertEqual(unbundled.count, 2)
        XCTAssertEqual(AppPermission.notifications.systemSettingsURLs(bundleIdentifier: "").count, 2)
    }

    func testNotificationsDeniedDoesNotBlockTheApp() {
        let statuses = AppPermission.allCases.map { PermissionStatus(id: $0, requirement: $0.requirement, state: .denied) }
        XCTAssertTrue(PermissionGate.evaluate(statuses).canEnterMainUI)
    }
}

final class WelcomePolicyTests: DefaultsTestCase {
    func testFirstRunShows() {
        XCTAssertTrue(WelcomePolicy.shouldShow(completedVersion: nil, currentVersion: 1, showAtLaunch: false))
    }

    func testCompletedSkipsUnlessToggleOn() {
        XCTAssertFalse(WelcomePolicy.shouldShow(completedVersion: 1, currentVersion: 1, showAtLaunch: false))
        XCTAssertTrue(WelcomePolicy.shouldShow(completedVersion: 1, currentVersion: 1, showAtLaunch: true))
    }

    func testNewOnboardingVersionShowsOnce() {
        XCTAssertTrue(WelcomePolicy.shouldShow(completedVersion: 1, currentVersion: 2, showAtLaunch: false))
        XCTAssertFalse(WelcomePolicy.shouldShow(completedVersion: 2, currentVersion: 2, showAtLaunch: false))
        XCTAssertFalse(WelcomePolicy.shouldShow(completedVersion: 3, currentVersion: 2, showAtLaunch: false))
    }

    func testPreferencesLifecycle() {
        let prefs = WelcomePreferences(defaults: defaults, currentVersion: 1)
        XCTAssertNil(prefs.completedVersion)
        XCTAssertFalse(prefs.showAtLaunch, "toggle defaults to off")
        XCTAssertTrue(prefs.shouldShowWelcome, "first run")

        prefs.markCompleted()
        XCTAssertEqual(prefs.completedVersion, 1)
        XCTAssertFalse(prefs.shouldShowWelcome)
        XCTAssertFalse(WelcomePreferences(defaults: defaults, currentVersion: 1).shouldShowWelcome, "persists")

        prefs.showAtLaunch = true
        XCTAssertTrue(defaults.bool(forKey: WelcomePreferences.showAtLaunchKey))
        XCTAssertTrue(prefs.shouldShowWelcome)
        prefs.showAtLaunch = false
        XCTAssertFalse(prefs.shouldShowWelcome)

        XCTAssertTrue(WelcomePreferences(defaults: defaults, currentVersion: 2).shouldShowWelcome, "onboarding changed")
    }

    func testGarbageCompletedVersionShows() {
        defaults.set("yes", forKey: WelcomePreferences.completedVersionKey)
        XCTAssertNil(WelcomePreferences(defaults: defaults).completedVersion)
        XCTAssertTrue(WelcomePreferences(defaults: defaults).shouldShowWelcome)
    }
}

final class LaunchFlowPolicyTests: XCTestCase {
    private let open = PermissionGateDecision<String>(blocking: [], recommended: [])
    private let recommended = PermissionGateDecision<String>(blocking: [], recommended: ["notifications"])
    private let blocked = PermissionGateDecision<String>(blocking: ["x"], recommended: [])

    func testFirstStep() {
        XCTAssertEqual(LaunchFlowPolicy.firstStep(welcomeDue: true, gate: open), .welcome)
        XCTAssertEqual(LaunchFlowPolicy.firstStep(welcomeDue: true, gate: blocked), .welcome)
        XCTAssertEqual(LaunchFlowPolicy.firstStep(welcomeDue: false, gate: open), .main)
        XCTAssertEqual(LaunchFlowPolicy.firstStep(welcomeDue: false, gate: recommended), .main,
                       "a missing optional permission doesn't interrupt a normal launch")
        XCTAssertEqual(LaunchFlowPolicy.firstStep(welcomeDue: false, gate: blocked), .permissions)
    }

    func testWelcomeAlwaysLeadsToPermissions() {
        XCTAssertEqual(LaunchFlowPolicy.step(after: .welcome, gate: open), .permissions)
        XCTAssertEqual(LaunchFlowPolicy.step(after: .welcome, gate: blocked), .permissions)
    }

    func testPermissionsGate() {
        XCTAssertEqual(LaunchFlowPolicy.step(after: .permissions, gate: open), .main)
        XCTAssertEqual(LaunchFlowPolicy.step(after: .permissions, gate: recommended), .main)
        XCTAssertEqual(LaunchFlowPolicy.step(after: .permissions, gate: blocked), .permissions)
    }
}
