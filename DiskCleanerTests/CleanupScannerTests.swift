import Foundation
import Testing
@testable import DiskCleaner

/// Locks the behaviour of the cleanup screen's folder scan, which existed before the uninstaller.
@Suite("CleanupScanner")
struct CleanupScannerTests {
    private func folderScan(_ path: String, group: CleanGroup = .safe, minSizeMB: Int? = nil, hiddenOnly: Bool? = nil,
                            skip: [String]? = nil, keepNewest: Bool? = nil) -> Rules.FolderScan {
        Rules.FolderScan(path: path, category: "Test", group: group, minSizeMB: minSizeMB,
                         hiddenOnly: hiddenOnly, skip: skip, keepNewest: keepNewest)
    }

    @Test func listsChildrenAndAppliesSkipPatterns() async throws {
        let home = try TempHome()
        try home.make("Caches/com.foo/a", bytes: 8_192)
        try home.make("Caches/com.apple.bar/a", bytes: 8_192)
        try home.make("Caches/.hidden/a", bytes: 8_192)
        let scan = folderScan(home.url.appendingPathComponent("Caches").path, skip: ["com.apple.*"])
        let scanner = CleanupScanner(rules: home.rules(folders: [scan]), home: home.path)

        let items = await scanner.scanFolder(scan)
        #expect(items.map(\.title) == ["com.foo"])
        #expect(items.first?.goesToTrash == false)
    }

    @Test func hiddenOnlyListsDotFolders() async throws {
        let home = try TempHome()
        try home.make(".tool/a", bytes: 8_192)
        try home.make("Visible/a", bytes: 8_192)
        let scan = folderScan(home.path, group: .review, hiddenOnly: true)
        let items = await CleanupScanner(rules: home.rules(), home: home.path).scanFolder(scan)
        #expect(items.map(\.title) == [".tool"])
        #expect(items.first?.goesToTrash == true)
    }

    @Test func minimumSizeHidesSmallFolders() async throws {
        let home = try TempHome()
        try home.make("Data/small/a", bytes: 1_024)
        try home.make("Data/big/a", bytes: 2 * 1_048_576)
        let scan = folderScan(home.url.appendingPathComponent("Data").path, minSizeMB: 1)
        let items = await CleanupScanner(rules: home.rules(), home: home.path).scanFolder(scan)
        #expect(items.map(\.title) == ["big"])
    }

    @Test func keepNewestMovesNewestToReview() async throws {
        let home = try TempHome()
        let old = try home.make("Support/16.0/a", bytes: 8_192)
        let new = try home.make("Support/17.0/a", bytes: 8_192)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -86_400)], ofItemAtPath: old.deletingLastPathComponent().path)
        try FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: new.deletingLastPathComponent().path)
        let scan = folderScan(home.url.appendingPathComponent("Support").path, keepNewest: true)
        let items = await CleanupScanner(rules: home.rules(), home: home.path).scanFolder(scan)
        #expect(items.first { $0.title == "17.0" }?.group == .review)
        #expect(items.first { $0.title == "16.0" }?.group == .safe)
    }

    @Test func protectedChildrenAreNeverListed() async throws {
        let home = try TempHome()
        try home.make("Caches/keep/a", bytes: 8_192)
        try home.make("Caches/drop/a", bytes: 8_192)
        let scan = folderScan(home.url.appendingPathComponent("Caches").path)
        let scanner = CleanupScanner(rules: home.rules(protected: ["Caches/keep"], folders: [scan]), home: home.path)
        let items = await scanner.scanFolder(scan)
        #expect(items.map(\.title) == ["drop"])
    }

    @Test func fixedItemsOnlyWhenPresent() async throws {
        let home = try TempHome()
        try home.make("npm/_cacache/a", bytes: 8_192)
        let fixed = [
            Rules.FixedItem(title: "npm", path: home.url.appendingPathComponent("npm/_cacache").path, category: "Package", group: .safe),
            Rules.FixedItem(title: "missing", path: home.url.appendingPathComponent("nope").path, category: "Package", group: .safe),
        ]
        let items = await CleanupScanner(rules: home.rules(fixed: fixed), home: home.path).scanFixedItems()
        #expect(items.map(\.title) == ["npm"])
    }

    @Test func emptyTrashRunsFirst() {
        let trash = CleanItem(id: "trash", title: "Trash", detail: "", category: "", group: .review, sizeBytes: 0,
                              action: .file(.emptyFolder(URL(fileURLWithPath: "/x"))))
        let file = CleanItem.path(URL(fileURLWithPath: "/y"), title: "y", category: "", group: .review, sizeBytes: 0)
        #expect(trash.runsFirst)
        #expect(!file.runsFirst)
        #expect(file.action == .file(.moveToTrash(URL(fileURLWithPath: "/y"))))
    }
}
