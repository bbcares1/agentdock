import XCTest
@testable import AgentDockCore

/// A fake file system: only the listed paths are directories. Records what was asked.
private final class FakeDirectories {
    let directories: Set<String>
    private(set) var queries: [String] = []

    init(_ directories: Set<String>) {
        self.directories = directories
    }

    func exists(_ path: String) -> Bool {
        queries.append(path)
        return directories.contains(path)
    }
}

final class LastSessionDirectoryResolveTests: XCTestCase {
    private func resolve(_ stored: String?, _ directories: Set<String>) -> URL? {
        let fake = FakeDirectories(directories)
        return LastSessionDirectory.panelStartDirectory(storedPath: stored, directoryExists: fake.exists)
    }

    func testStoredFolderExists() {
        let url = resolve("/Users/me/code/api", ["/Users/me/code/api", "/Users/me/code"])
        XCTAssertEqual(url?.path, "/Users/me/code/api")
        XCTAssertEqual(url?.isFileURL, true)
        XCTAssertEqual(url?.hasDirectoryPath, true)
    }

    func testStoredFolderMissingFallsBackToParent() {
        XCTAssertEqual(resolve("/Users/me/code/deleted", ["/Users/me/code"])?.path, "/Users/me/code")
    }

    func testBothMissingGivesSystemDefault() {
        XCTAssertNil(resolve("/Users/me/gone/deleted", ["/Users/me", "/Users", "/"]))
    }

    func testOnlyImmediateParentIsTried() {
        let fake = FakeDirectories(["/a"])
        XCTAssertNil(LastSessionDirectory.panelStartDirectory(storedPath: "/a/b/c", directoryExists: fake.exists))
        XCTAssertEqual(fake.queries, ["/a/b/c", "/a/b"], "never walks up to the grandparent")
    }

    func testParentNotCheckedWhenFolderExists() {
        let fake = FakeDirectories(["/a/b"])
        XCTAssertEqual(LastSessionDirectory.panelStartDirectory(storedPath: "/a/b", directoryExists: fake.exists)?.path, "/a/b")
        XCTAssertEqual(fake.queries, ["/a/b"])
    }

    func testStoredPathIsAFileCountsAsMissing() {
        // "/a/notes.txt" exists as a file, so the directory check says no: fall back to the parent.
        XCTAssertEqual(resolve("/a/notes.txt", ["/a"])?.path, "/a")
        XCTAssertNil(resolve("/a/notes.txt", []))
        XCTAssertNil(LastSessionDirectory.existingFolder(storedPath: "/a/notes.txt", directoryExists: { $0 == "/a" }))
    }

    func testNilEmptyAndGarbageGiveSystemDefault() {
        let everything: (String) -> Bool = { _ in true }
        for stored in [nil, "", " ", "\n", "relative/path", "~/code", "42", "https://example.com/x",
                       "file:", "/a\0b", "garbage"] as [String?] {
            XCTAssertNil(LastSessionDirectory.panelStartDirectory(storedPath: stored, directoryExists: everything),
                         "stored: \(String(describing: stored))")
            XCTAssertNil(LastSessionDirectory.existingFolder(storedPath: stored, directoryExists: everything))
        }
    }

    func testGarbageNeverReachesTheFileSystemCheck() {
        let fake = FakeDirectories([])
        _ = LastSessionDirectory.panelStartDirectory(storedPath: "not a path", directoryExists: fake.exists)
        _ = LastSessionDirectory.panelStartDirectory(storedPath: nil, directoryExists: fake.exists)
        XCTAssertEqual(fake.queries, [])
    }

    func testRootHasNoParent() {
        let fake = FakeDirectories([])
        XCTAssertNil(LastSessionDirectory.panelStartDirectory(storedPath: "/", directoryExists: fake.exists))
        XCTAssertEqual(fake.queries, ["/"])
        XCTAssertEqual(resolve("/", ["/"])?.path, "/")
    }

    func testTopLevelFolderFallsBackToRoot() {
        XCTAssertEqual(resolve("/Volumes", ["/"])?.path, "/")
    }

    func testFileURLStringsAreAccepted() {
        XCTAssertEqual(resolve("file:///Users/me/My%20Code/", ["/Users/me/My Code"])?.path, "/Users/me/My Code")
        XCTAssertEqual(resolve("file:///Users/me/gone", ["/Users/me"])?.path, "/Users/me")
    }

    func testNormalization() {
        XCTAssertEqual(LastSessionDirectory.normalizedPath("/a/b/"), "/a/b")
        XCTAssertEqual(LastSessionDirectory.normalizedPath("//a//b"), "/a/b")
        XCTAssertEqual(LastSessionDirectory.normalizedPath("/a/./b/../c"), "/a/c")
        XCTAssertEqual(LastSessionDirectory.normalizedPath("/../.."), "/")
        XCTAssertEqual(LastSessionDirectory.normalizedPath("/"), "/")
        XCTAssertEqual(LastSessionDirectory.normalizedPath("/with space/ü"), "/with space/ü")
        XCTAssertNil(LastSessionDirectory.normalizedPath("a/b"))
        XCTAssertNil(LastSessionDirectory.normalizedPath(""))
        // Trailing slash doesn't change the parent: "/a/b/" falls back to "/a".
        XCTAssertEqual(resolve("/a/b/", ["/a"])?.path, "/a")
    }
}

final class LastSessionDirectoryPersistenceTests: DefaultsTestCase {
    func testNothingStoredByDefault() {
        let store = LastSessionDirectory(defaults: defaults)
        XCTAssertNil(store.storedPath)
        XCTAssertNil(store.panelStartDirectory(directoryExists: { _ in true }))
        XCTAssertNil(store.existingFolder(directoryExists: { _ in true }))
    }

    func testSaveLoadRoundTrip() {
        let store = LastSessionDirectory(defaults: defaults)
        store.save(URL(fileURLWithPath: "/Users/me/code/api", isDirectory: true))
        XCTAssertEqual(defaults.string(forKey: LastSessionDirectory.defaultsKey), "/Users/me/code/api")

        // A fresh instance on the same suite sees it.
        let reloaded = LastSessionDirectory(defaults: defaults)
        XCTAssertEqual(reloaded.storedPath, "/Users/me/code/api")
        XCTAssertEqual(reloaded.panelStartDirectory(directoryExists: { $0 == "/Users/me/code/api" })?.path, "/Users/me/code/api")
        XCTAssertEqual(reloaded.existingFolder(directoryExists: { $0 == "/Users/me/code/api" })?.path, "/Users/me/code/api")
    }

    func testRoundTripThroughASecondDefaultsObject() {
        LastSessionDirectory(defaults: defaults).save(URL(fileURLWithPath: "/tmp/project", isDirectory: true))
        let other = UserDefaults(suiteName: suiteName)!
        XCTAssertEqual(LastSessionDirectory(defaults: other).storedPath, "/tmp/project")
    }

    func testLatestPickWins() {
        let store = LastSessionDirectory(defaults: defaults)
        store.save(URL(fileURLWithPath: "/one", isDirectory: true))
        store.save(URL(fileURLWithPath: "/two/three/", isDirectory: true))
        XCTAssertEqual(store.storedPath, "/two/three")
    }

    func testSaveIgnoresNonFileURLs() {
        let store = LastSessionDirectory(defaults: defaults)
        store.save(URL(fileURLWithPath: "/kept", isDirectory: true))
        store.save(URL(string: "https://example.com/folder")!)
        XCTAssertEqual(store.storedPath, "/kept")
    }

    func testRemovedFolderFallsBackAfterReload() {
        LastSessionDirectory(defaults: defaults).save(URL(fileURLWithPath: "/Users/me/code/deleted", isDirectory: true))
        let store = LastSessionDirectory(defaults: defaults)
        let isDir: (String) -> Bool = { $0 == "/Users/me/code" }
        XCTAssertEqual(store.panelStartDirectory(directoryExists: isDir)?.path, "/Users/me/code")
        XCTAssertNil(store.existingFolder(directoryExists: isDir), "a missing folder is never pre-filled")
    }

    func testGarbageInDefaults() {
        let store = LastSessionDirectory(defaults: defaults)
        for value in ["", "relative", "https://example.com"] {
            defaults.set(value, forKey: LastSessionDirectory.defaultsKey)
            XCTAssertNil(store.storedPath, value)
            XCTAssertNil(store.panelStartDirectory(directoryExists: { _ in true }), value)
        }
        defaults.set(42, forKey: LastSessionDirectory.defaultsKey)
        XCTAssertNil(store.panelStartDirectory(directoryExists: { _ in true }))
        defaults.set(Data([0xff, 0x00]), forKey: LastSessionDirectory.defaultsKey)
        XCTAssertNil(store.panelStartDirectory(directoryExists: { _ in true }))
        defaults.set(["/a"], forKey: LastSessionDirectory.defaultsKey)
        XCTAssertNil(store.panelStartDirectory(directoryExists: { _ in true }))
    }
}
