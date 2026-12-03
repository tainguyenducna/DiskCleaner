import Foundation
import Testing
@testable import DiskCleaner

@Suite("DerivedData")
struct DerivedDataTests {
    private static let hash = "abcdefghijklmnopqrstuvwxyzab"

    private func derivedData(in home: TempHome) -> URL {
        home.url.appendingPathComponent("Library/Developer/Xcode/DerivedData")
    }

    private func writeInfo(_ folder: URL, workspace: String, lastAccessed: Date) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let plist: [String: Any] = ["WorkspacePath": workspace, "LastAccessedDate": lastAccessed]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: folder.appendingPathComponent("info.plist"))
    }

    // MARK: - PathGuard

    @Test func derivedDataStaysProtectedByDefault() throws {
        let home = try TempHome()
        let project = try home.make("Library/Developer/Xcode/DerivedData/App-\(Self.hash)/")
        let guardian = PathGuard(rules: home.rules(), home: home.path)
        #expect(!guardian.isAllowed(project))
    }

    @Test func openedGuardAllowsOnlyContents() throws {
        let home = try TempHome()
        let root = derivedData(in: home)
        let project = try home.make("Library/Developer/Xcode/DerivedData/App-\(Self.hash)/")
        let guardian = PathGuard(rules: home.rules(protected: [".ssh"]), home: home.path).openingContents(of: root)

        #expect(guardian.isAllowed(project))
        #expect(guardian.isAllowed(project.appendingPathComponent("Build/Products")))
        // The folder itself and everything above it stay blocked.
        #expect(!guardian.isAllowed(root))
        #expect(!guardian.isAllowed(root.deletingLastPathComponent()))
        #expect(!guardian.isAllowed(home.url.appendingPathComponent("Library")))
        // Other protected paths are untouched.
        #expect(!guardian.isAllowed(home.url.appendingPathComponent(".ssh/id_rsa")))
    }

    @Test func openingAnotherFolderDoesNotOpenDerivedData() throws {
        let home = try TempHome()
        let project = try home.make("Library/Developer/Xcode/DerivedData/App-\(Self.hash)/")
        let guardian = PathGuard(rules: home.rules(), home: home.path)
            .openingContents(of: home.url.appendingPathComponent("Library/Caches"))
        #expect(!guardian.isAllowed(project))
    }

    @Test func customLocationOutsideHomeOpensOnlyItsContents() throws {
        let home = try TempHome()
        let disk = try TempHome() // another volume, outside the home folder
        let root = try disk.make("Builds/DerivedData/")
        let project = try disk.make("Builds/DerivedData/App-\(Self.hash)/")
        let guardian = PathGuard(rules: home.rules(), home: home.path).openingContents(of: root)

        #expect(guardian.isAllowed(project))
        #expect(!guardian.isAllowed(root))
        #expect(!guardian.isAllowed(root.deletingLastPathComponent()))
        #expect(!guardian.isAllowed(disk.url.appendingPathComponent("Other")))
        // Without opening, nothing outside home is allowed.
        #expect(!PathGuard(rules: home.rules(), home: home.path).isAllowed(project))
    }

    @Test func customLocationNearTheRootIsNotOpened() throws {
        let home = try TempHome()
        let base = PathGuard(rules: home.rules(), home: home.path)
        // A DerivedData setting pointing at a whole disk, `/`, or home must not open it.
        #expect(!base.openingContents(of: URL(fileURLWithPath: "/Volumes/SSD")).isAllowed(URL(fileURLWithPath: "/Volumes/SSD/Projects")))
        #expect(!base.openingContents(of: URL(fileURLWithPath: "/")).isAllowed(URL(fileURLWithPath: "/etc/hosts")))
        let homeParent = home.url.deletingLastPathComponent()
        #expect(!base.openingContents(of: homeParent).isAllowed(homeParent.appendingPathComponent("someone-else")))
    }

    @Test func removerDeletesProjectButNotRoot() async throws {
        let home = try TempHome()
        let root = derivedData(in: home)
        let project = try home.make("Library/Developer/Xcode/DerivedData/App-\(Self.hash)/Build/data")
            .deletingLastPathComponent().deletingLastPathComponent()
        let remover = FileRemover(pathGuard: PathGuard(rules: home.rules(), home: home.path).openingContents(of: root))

        try await remover.perform(.removePermanently(project))
        #expect(!FileManager.default.fileExists(atPath: project.path))
        await #expect(throws: RemovalError.self) {
            try await remover.perform(.removePermanently(root))
        }
        #expect(FileManager.default.fileExists(atPath: root.path))
    }

    // MARK: - Scanner

    @Test func readsInfoPlistAndDetectsOrphans() throws {
        let home = try TempHome()
        let root = derivedData(in: home)
        let existing = try home.make("Code/Live/Live.xcworkspace/")
        let used = Date(timeIntervalSinceNow: -3_600)
        try writeInfo(root.appendingPathComponent("Live-\(Self.hash)"), workspace: existing.path, lastAccessed: used)
        try writeInfo(root.appendingPathComponent("Gone-\(Self.hash)"), workspace: home.url.appendingPathComponent("Code/Gone/Gone.xcodeproj").path, lastAccessed: used)

        let scanner = DerivedDataScanner(root: root)
        let live = scanner.item(for: root.appendingPathComponent("Live-\(Self.hash)"))
        let gone = scanner.item(for: root.appendingPathComponent("Gone-\(Self.hash)"))

        #expect(live.name == "Live")
        #expect(live.workspaceURL?.path == existing.path)
        #expect(!live.isOrphaned)
        #expect(abs((live.lastAccessed ?? .distantPast).timeIntervalSince(used)) < 1)
        #expect(gone.name == "Gone")
        #expect(gone.isOrphaned)
    }

    @Test func foldersWithoutInfoPlist() throws {
        let home = try TempHome()
        let root = derivedData(in: home)
        try home.make("Library/Developer/Xcode/DerivedData/Old-\(Self.hash)/")
        try home.make("Library/Developer/Xcode/DerivedData/ModuleCache.noindex/")
        let scanner = DerivedDataScanner(root: root)

        let old = scanner.item(for: root.appendingPathComponent("Old-\(Self.hash)"))
        #expect(old.isProject)
        #expect(old.name == "Old")
        #expect(!old.isOrphaned)

        let cache = scanner.item(for: root.appendingPathComponent("ModuleCache.noindex"))
        #expect(cache.kind == .sharedCache)
        #expect(cache.name == "Module cache")
    }

    @Test(arguments: [
        ("App-\(hash)", true),
        ("My-App-\(hash)", true),
        ("ModuleCache.noindex", false),
        ("SDKExplicitPrecompiledModules", false),
        ("App-ABCDEFGHIJKLMNOPQRSTUVWXYZAB", false),
        ("App-abc", false),
    ])
    func projectFolderPattern(name: String, expected: Bool) {
        #expect(DerivedDataScanner.looksLikeProjectFolder(name) == expected)
    }

    @Test func projectNameFromFolder() {
        #expect(DerivedDataScanner.projectName(folderName: "My-App-\(Self.hash)", workspace: nil) == "My-App")
        #expect(DerivedDataScanner.projectName(folderName: "x", workspace: URL(fileURLWithPath: "/a/Shop.xcworkspace")) == "Shop")
    }

    @Test func staleOnlyForProjects() {
        let old = Date(timeIntervalSinceNow: -40 * 86_400)
        let url = URL(fileURLWithPath: "/x")
        let project = DerivedDataItem(url: url, name: "A", kind: .project(workspace: nil), lastAccessed: old, isOrphaned: false)
        let cache = DerivedDataItem(url: url, name: "C", kind: .sharedCache, lastAccessed: old, isOrphaned: false)
        #expect(project.isStale(days: 30))
        #expect(!project.isStale(days: 60))
        #expect(!cache.isStale(days: 30))
    }

    @Test func scanSkipsSymlinksAndHiddenAndSortsBySize() async throws {
        let home = try TempHome()
        let root = derivedData(in: home)
        try home.make("Library/Developer/Xcode/DerivedData/Small-\(Self.hash)/a", bytes: 1_024)
        try home.make("Library/Developer/Xcode/DerivedData/Big-\(Self.hash)/a", bytes: 1_048_576)
        try home.make("Library/Developer/Xcode/DerivedData/.DS_Store")
        let outside = try home.make("Elsewhere/")
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("Link-\(Self.hash)"), withDestinationURL: outside)

        let items = await DerivedDataScanner(root: root).scan()
        #expect(items.map(\.name) == ["Big", "Small"])
    }
}
