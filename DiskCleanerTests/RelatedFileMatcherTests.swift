import Foundation
import Testing
@testable import DiskCleaner

@Suite("RelatedFileMatcher")
struct RelatedFileMatcherTests {
    // MARK: - Fixtures

    private static func app(_ name: String, _ bundleID: String) -> InstalledApp {
        InstalledApp(url: URL(fileURLWithPath: "/Applications/\(name).app"), name: name, bundleID: bundleID,
                     version: nil, lastUsed: nil, isAppStore: false)
    }

    private static func entry(_ folder: String, _ name: String, _ kind: RelatedFileKind) -> LibraryEntry {
        LibraryEntry(url: URL(fileURLWithPath: "/Users/test/Library/\(folder)/\(name)"), kind: kind)
    }

    /// Chrome, Chrome Canary (separate app), VS Code (names "Code"), Shazam, Excel; Safari as a
    /// system app that cannot be uninstalled.
    private static func catalog() -> AppCatalog {
        let apps = [
            app("Google Chrome", "com.google.Chrome"),
            app("Google Chrome Canary", "com.google.Chrome.canary"),
            app("Visual Studio Code", "com.microsoft.VSCode"),
            app("Shazam", "com.shazam.mac.Shazam"),
            app("Microsoft Excel", "com.microsoft.Excel"),
        ]
        var owners: [String: BundleOwner] = [:]
        for (index, app) in apps.enumerated() { owners[app.bundleID.lowercased()] = .app(index) }
        owners["com.microsoft.vscode.helper"] = .app(2)
        owners["com.apple.safari"] = .other
        var namesPerApp = apps.map { [$0.name] }
        namesPerApp[2] += ["Code", "Electron"]
        let names = AppCatalog.uniqueNameOwners(namesPerApp)
        return AppCatalog(apps: apps, owners: owners, nameOwners: names)
    }

    private static let nothingInstalled = RelatedFileMatcher.SystemChecks(
        isAppKnown: { _ in false },
        launchAgentProgramExists: { _ in false }
    )

    private func match(_ entries: [LibraryEntry], checks: RelatedFileMatcher.SystemChecks = nothingInstalled) -> RelatedFileMatcher.Result {
        RelatedFileMatcher(catalog: Self.catalog(), checks: checks).match(entries)
    }

    private func files(of name: String, in result: RelatedFileMatcher.Result) -> [String] {
        result.apps.first { $0.name == name }?.files.map(\.url.lastPathComponent).sorted() ?? []
    }

    // MARK: - normalizedID

    @Test(arguments: [
        ("com.foo.App.plist", "com.foo.App"),
        ("com.foo.App.savedState", "com.foo.App"),
        ("com.foo.App.binarycookies", "com.foo.App"),
        ("com.foo.App.798F1C0B-174C-5E21-BFF0-A86CA31125C9.plist", "com.foo.App"),
        ("com.foo.App.0123456789ab.plist", "com.foo.App"),
        ("6N38VWS5BX.ru.keepcoder.Telegram", "ru.keepcoder.Telegram"),
        ("group.net.whatsapp.WhatsApp.shared", "net.whatsapp.WhatsApp.shared"),
        ("4GWDBCF5A4.group.com.shazam", "com.shazam"),
        ("UBF8T346G9.Office", "UBF8T346G9.Office"),
        ("Code", "Code"),
    ])
    func normalizedID(name: String, expected: String) {
        #expect(RelatedFileMatcher.normalizedID(name) == expected)
    }

    // MARK: - Matching installed apps

    @Test func matchesByBundleIDPrefix() {
        let result = match([
            Self.entry("Caches", "com.google.Chrome", .caches),
            Self.entry("Preferences", "com.google.Chrome.plist", .preferences),
            Self.entry("Caches", "com.microsoft.VSCode.ShipIt", .caches),
        ])
        #expect(files(of: "Google Chrome", in: result) == ["com.google.Chrome", "com.google.Chrome.plist"])
        #expect(files(of: "Visual Studio Code", in: result) == ["com.microsoft.VSCode.ShipIt"])
    }

    @Test func longestBundleIDWins() {
        let result = match([Self.entry("Caches", "com.google.Chrome.canary", .caches)])
        #expect(files(of: "Google Chrome", in: result).isEmpty)
        #expect(files(of: "Google Chrome Canary", in: result) == ["com.google.Chrome.canary"])
    }

    @Test func matchesEmbeddedHelperID() {
        let result = match([Self.entry("Caches", "com.microsoft.VSCode.helper", .caches)])
        #expect(files(of: "Visual Studio Code", in: result) == ["com.microsoft.VSCode.helper"])
    }

    @Test func groupContainerWithTeamPrefix() {
        let result = match([Self.entry("Group Containers", "UBF8T346G9.com.microsoft.Excel", .groupContainers)])
        #expect(files(of: "Microsoft Excel", in: result) == ["UBF8T346G9.com.microsoft.Excel"])
    }

    @Test func appNameMatchIsMarkedButKept() {
        let result = match([Self.entry("Application Support", "Code", .appSupport)])
        let file = result.apps.first { $0.name == "Visual Studio Code" }?.files.first
        #expect(file?.match == .appName)
        #expect(file?.isUncertain == false)
    }

    @Test func appNameMatchOnlyInDataFolders() {
        // A plist called "Code" is not traced by name.
        let result = match([Self.entry("Preferences", "Code.plist", .preferences)])
        #expect(files(of: "Visual Studio Code", in: result).isEmpty)
    }

    @Test func sharedNamesAreNotMatched() {
        let apps = [Self.app("A", "com.a.one"), Self.app("B", "com.b.two")]
        let names = AppCatalog.uniqueNameOwners([["Electron"], ["Electron"]])
        #expect(names["electron"] == nil)
        let catalog = AppCatalog(apps: apps, owners: ["com.a.one": .app(0), "com.b.two": .app(1)], nameOwners: names)
        let result = RelatedFileMatcher(catalog: catalog, checks: Self.nothingInstalled)
            .match([Self.entry("Application Support", "Electron", .appSupport)])
        #expect(result.apps.allSatisfy { $0.files.isEmpty })
    }

    @Test func vendorPrefixIsUncertain() {
        let result = match([Self.entry("Group Containers", "4GWDBCF5A4.group.com.shazam", .groupContainers)])
        let file = result.apps.first { $0.name == "Shazam" }?.files.first
        #expect(file?.match == .vendor)
        #expect(file?.isUncertain == true)
    }

    @Test func vendorPrefixSharedByTwoAppsIsSkipped() {
        // `com.microsoft.plist` could belong to VS Code or Excel: neither gets it, and it is not
        // a leftover either.
        let result = match([Self.entry("Preferences", "com.microsoft.plist", .preferences)])
        #expect(result.apps.allSatisfy { $0.files.isEmpty })
        #expect(result.leftovers.isEmpty)
    }

    @Test func systemAppFilesAreIgnored() {
        let result = match([Self.entry("Containers", "com.apple.Safari", .containers)])
        #expect(result.apps.allSatisfy { $0.files.isEmpty })
        #expect(result.leftovers.isEmpty)
    }

    // MARK: - Leftovers

    @Test func uninstalledAppDataIsLeftoverAndGrouped() {
        let result = match([
            Self.entry("Containers", "com.tinyspeck.slackmacgap", .containers),
            Self.entry("Group Containers", "BQR82RBBHL.com.tinyspeck.slackmacgap", .groupContainers),
            Self.entry("Containers", "com.tinyspeck.slackmacgap.share", .containers),
        ])
        #expect(result.leftovers.count == 1)
        #expect(result.leftovers.first?.displayName == "com.tinyspeck.slackmacgap")
        #expect(result.leftovers.first?.files.count == 3)
    }

    @Test func cacheOnlyGroupsAreNotLeftovers() {
        // Command-line tools (SwiftPM) only leave caches; the cleanup screen handles those.
        let result = match([Self.entry("Caches", "org.swift.swiftpm", .caches)])
        #expect(result.leftovers.isEmpty)
    }

    @Test func vagueOrSystemNamesAreNotLeftovers() {
        let result = match([
            Self.entry("Application Support", "zmeta.json", .appSupport),
            Self.entry("Preferences", "io.sentry.plist", .preferences),
            Self.entry("Group Containers", "group.is.workflow.my.app", .groupContainers),
            Self.entry("Containers", "com.apple.Notes", .containers),
            Self.entry("Application Support", "SomeVendor", .appSupport),
        ])
        #expect(result.leftovers.isEmpty)
    }

    @Test func twoPartIDsAllowedInContainers() {
        let result = match([Self.entry("Containers", "com.ClaudeUsage", .containers)])
        #expect(result.leftovers.map(\.displayName) == ["com.ClaudeUsage"])
    }

    @Test func appKnownToLaunchServicesIsNotLeftover() {
        let checks = RelatedFileMatcher.SystemChecks(isAppKnown: { $0 == "com.foo.Elsewhere" }, launchAgentProgramExists: { _ in false })
        let result = match([Self.entry("Containers", "com.foo.Elsewhere", .containers)], checks: checks)
        #expect(result.leftovers.isEmpty)
    }

    @Test func launchAgentWithExistingProgramIsNotLeftover() {
        let entries = [
            Self.entry("LaunchAgents", "org.postgresql.agent.plist", .launchAgents),
            Self.entry("Preferences", "org.postgresql.agent.plist", .preferences),
        ]
        let alive = RelatedFileMatcher.SystemChecks(isAppKnown: { _ in false }, launchAgentProgramExists: { _ in true })
        let result = match(entries, checks: alive)
        #expect(result.leftovers.first?.files.map(\.kind) == [.preferences])
    }

    @Test func sameVendorWarning() {
        let result = match([Self.entry("Containers", "com.microsoft.Word", .containers)])
        #expect(result.leftovers.first?.sameVendorApp == "Microsoft Excel, Visual Studio Code")
    }

    // MARK: - Deletion mode

    @Test func operationFollowsKind() {
        let url = URL(fileURLWithPath: "/x")
        #expect(RelatedFile(url: url, kind: .bundle).operation == .trashApp(url))
        #expect(RelatedFile(url: url, kind: .caches).operation == .removePermanently(url))
        #expect(RelatedFile(url: url, kind: .logs).operation == .removePermanently(url))
        #expect(RelatedFile(url: url, kind: .appSupport).operation == .moveToTrash(url))
        #expect(RelatedFile(url: url, kind: .containers).operation == .moveToTrash(url))
    }
}
