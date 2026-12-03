import Foundation
import Testing
@testable import DiskCleaner

@Suite("Rules")
struct RulesTests {
    private func decode(_ json: String) throws -> Rules {
        try JSONDecoder().decode(Rules.self, from: Data(json.utf8))
    }

    @Test func missingSectionsCountAsEmpty() throws {
        let rules = try decode(#"{ "protectedPaths": ["~/.ssh"] }"#)
        #expect(rules.protectedPaths == ["~/.ssh"])
        #expect(rules.fixedItems.isEmpty)
        #expect(rules.folderScans.isEmpty)
        #expect(try decode("{}").protectedPaths.isEmpty)
    }

    @Test func invalidEntryStillFails() {
        // Only whole sections may be left out; a broken entry is still reported to the user.
        #expect(throws: DecodingError.self) {
            try decode(#"{ "fixedItems": [{ "title": "x", "path": "~/x", "category": "c", "group": "oops" }] }"#)
        }
    }

    @Test func bundledRulesDecode() throws {
        // Tests run inside the app, so `Bundle.main` is DiskCleaner.app.
        let url = try #require(Bundle.main.url(forResource: "rules", withExtension: "json"))
        let rules = try JSONDecoder().decode(Rules.self, from: Data(contentsOf: url))
        #expect(!rules.protectedPaths.isEmpty)
        #expect(!rules.fixedItems.isEmpty)
        #expect(!rules.folderScans.isEmpty)
    }

    @Test func defaultProtectedPathsAreAddedToOlderUserRules() {
        let user = Rules(protectedPaths: ["~/.ssh", "~/Work"], fixedItems: [], folderScans: [])
        let defaults = Rules(protectedPaths: ["~/.ssh", "~/.gnupg"], fixedItems: [], folderScans: [])
        let merged = user.updated(from: defaults)
        #expect(merged.protectedPaths == ["~/.ssh", "~/Work", "~/.gnupg"])
    }

    @Test func mergeTreatsTildeAndFullPathAsTheSame() {
        let user = Rules(protectedPaths: ["~/.ssh".expandingTilde], fixedItems: [], folderScans: [])
        let defaults = Rules(protectedPaths: ["~/.ssh"], fixedItems: [], folderScans: [])
        #expect(user.updated(from: defaults).protectedPaths.count == 1)
    }

    @Test func mergeKeepsTheUsersScanLists() {
        let item = Rules.FixedItem(title: "A", path: "~/a", category: "c", group: .safe, note: nil)
        let user = Rules(protectedPaths: [], fixedItems: [item], folderScans: [])
        let defaults = Rules(protectedPaths: ["~/.ssh"], fixedItems: [], folderScans: [])
        let merged = user.updated(from: defaults)
        #expect(merged.fixedItems.map(\.title) == ["A"])
        #expect(merged.folderScans.isEmpty)
    }

    // MARK: - English texts

    @Test func englishFieldsAreOptional() throws {
        let rules = try decode(#"""
        { "fixedItems": [{ "title": "Cache npm", "titleEn": "npm cache", "path": "~/.npm", "category": "Package", "group": "safe" }],
          "folderScans": [{ "path": "~", "category": "Thư mục ẩn", "categoryEn": "Hidden folders", "group": "review" }] }
        """#)
        #expect(rules.fixedItems.first?.titleEn == "npm cache")
        #expect(rules.fixedItems.first?.noteEn == nil)
        #expect(rules.folderScans.first?.categoryEn == "Hidden folders")
        // Tests run in Vietnamese.
        #expect(rules.fixedItems.first?.localizedTitle == "Cache npm")
    }

    @Test func olderUserRulesGetEnglishOfUnchangedEntries() {
        let old = Rules.FixedItem(title: "Store pnpm", path: "~/Library/pnpm/store", category: "Package", group: .review,
                                  note: "Ghi chú")
        var base = old
        base.titleEn = "pnpm store"
        base.noteEn = "Note"
        let oldScan = Rules.FolderScan(path: "~", category: "Thư mục ẩn", group: .review)
        var baseScan = oldScan
        baseScan.categoryEn = "Hidden folders"

        let merged = Rules(protectedPaths: [], fixedItems: [old], folderScans: [oldScan])
            .updated(from: Rules(protectedPaths: [], fixedItems: [base], folderScans: [baseScan]))
        #expect(merged.fixedItems.first?.titleEn == "pnpm store")
        #expect(merged.fixedItems.first?.noteEn == "Note")
        #expect(merged.folderScans.first?.categoryEn == "Hidden folders")
    }

    @Test func textsTheUserRewroteKeepNoEnglish() {
        var mine = Rules.FixedItem(title: "pnpm của tôi", path: "~/Library/pnpm/store", category: "Package", group: .review,
                                   note: "Ghi chú riêng")
        var base = Rules.FixedItem(title: "Store pnpm", path: "~/Library/pnpm/store", category: "Package", group: .review,
                                   note: "Ghi chú")
        base.titleEn = "pnpm store"
        base.noteEn = "Note"
        let merged = Rules(protectedPaths: [], fixedItems: [mine], folderScans: [])
            .updated(from: Rules(protectedPaths: [], fixedItems: [base], folderScans: []))
        #expect(merged.fixedItems.first?.titleEn == nil)
        #expect(merged.fixedItems.first?.noteEn == nil)
        // An English text the user wrote is kept.
        mine.titleEn = "My pnpm"
        let kept = Rules(protectedPaths: [], fixedItems: [mine], folderScans: [])
            .updated(from: Rules(protectedPaths: [], fixedItems: [base], folderScans: []))
        #expect(kept.fixedItems.first?.titleEn == "My pnpm")
    }

    /// Every Vietnamese text in the bundled `rules.json` (one with non-ASCII letters) needs an
    /// English one, or the English interface shows Vietnamese.
    @Test func bundledVietnameseTextsHaveEnglish() throws {
        let url = try #require(Bundle.main.url(forResource: "rules", withExtension: "json"))
        let rules = try JSONDecoder().decode(Rules.self, from: Data(contentsOf: url))
        func isVietnamese(_ text: String?) -> Bool { text.map { !$0.allSatisfy(\.isASCII) } ?? false }

        for item in rules.fixedItems {
            #expect(!isVietnamese(item.title) || item.titleEn != nil, "titleEn missing: \(item.title)")
            #expect(!isVietnamese(item.category) || item.categoryEn != nil, "categoryEn missing: \(item.category)")
            #expect(!isVietnamese(item.note) || item.noteEn != nil, "noteEn missing: \(item.note ?? "")")
        }
        for scan in rules.folderScans {
            #expect(!isVietnamese(scan.category) || scan.categoryEn != nil, "categoryEn missing: \(scan.category)")
        }
    }
}
