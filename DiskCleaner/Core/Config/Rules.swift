import Foundation

/// Scan configuration, loaded from `rules.json` so the list can be changed without editing code.
///
/// Texts are written in Vietnamese; an optional `…En` field next to one (`titleEn`, `noteEn`,
/// `categoryEn`) is shown instead when the app is in English.
struct Rules: Codable, Sendable {
    /// Paths that are never shown or deleted, together with every ancestor folder that contains them.
    var protectedPaths: [String]
    /// Single paths that are offered as one item each when they exist.
    var fixedItems: [FixedItem]
    /// Folders whose direct children are offered as separate items.
    var folderScans: [FolderScan]

    struct FixedItem: Codable, Sendable {
        var title: String
        var path: String
        var category: String
        var group: CleanGroup
        var note: String?
        var titleEn: String?
        var categoryEn: String?
        var noteEn: String?

        var localizedTitle: String { L(title, titleEn ?? title) }
        var localizedCategory: String { L(category, categoryEn ?? category) }
        var localizedNote: String? { note.map { L($0, noteEn ?? $0) } }
    }

    struct FolderScan: Codable, Sendable {
        var path: String
        var category: String
        var group: CleanGroup
        /// Children smaller than this are hidden.
        var minSizeMB: Int?
        /// `true` lists only dot-entries (e.g. `~/.vscode`); otherwise dot-entries are ignored.
        var hiddenOnly: Bool?
        /// Child names to ignore, as shell glob patterns.
        var skip: [String]?
        /// The most recently modified child is moved to the `review` group.
        var keepNewest: Bool?
        var categoryEn: String?

        var localizedCategory: String { L(category, categoryEn ?? category) }
    }

    static let empty = Rules(protectedPaths: [], fixedItems: [], folderScans: [])

    private enum CodingKeys: String, CodingKey {
        case protectedPaths, fixedItems, folderScans
    }

    /// The user's copy brought up to date with the bundled `defaults`, for a `rules.json` written
    /// by an older version of the app:
    /// - every protected path of `defaults` is added. A user can add protected paths but cannot
    ///   remove the built-in ones.
    /// - entries the user has not changed get the English texts of the matching default entry
    ///   (same path, same Vietnamese text). Texts the user rewrote are left alone.
    func updated(from defaults: Rules) -> Rules {
        var merged = self
        let existing = Set(protectedPaths.map(\.expandingTilde))
        merged.protectedPaths += defaults.protectedPaths.filter { !existing.contains($0.expandingTilde) }

        let defaultItems = Dictionary(defaults.fixedItems.map { ($0.path.expandingTilde, $0) }) { first, _ in first }
        for index in merged.fixedItems.indices {
            guard let base = defaultItems[merged.fixedItems[index].path.expandingTilde] else { continue }
            merged.fixedItems[index].fillEnglish(from: base)
        }
        let defaultScans = Dictionary(defaults.folderScans.map { ($0.path.expandingTilde, $0) }) { first, _ in first }
        for index in merged.folderScans.indices {
            guard let base = defaultScans[merged.folderScans[index].path.expandingTilde] else { continue }
            merged.folderScans[index].fillEnglish(from: base)
        }
        return merged
    }
}

extension Rules {
    /// A missing top-level list counts as empty, so deleting one section from `rules.json` does
    /// not make the whole file unreadable.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        protectedPaths = try container.decodeIfPresent([String].self, forKey: .protectedPaths) ?? []
        fixedItems = try container.decodeIfPresent([FixedItem].self, forKey: .fixedItems) ?? []
        folderScans = try container.decodeIfPresent([FolderScan].self, forKey: .folderScans) ?? []
    }
}

private extension Rules.FixedItem {
    mutating func fillEnglish(from base: Rules.FixedItem) {
        if titleEn == nil, title == base.title { titleEn = base.titleEn }
        if categoryEn == nil, category == base.category { categoryEn = base.categoryEn }
        if noteEn == nil, note != nil, note == base.note { noteEn = base.noteEn }
    }
}

private extension Rules.FolderScan {
    mutating func fillEnglish(from base: Rules.FolderScan) {
        if categoryEn == nil, category == base.category { categoryEn = base.categoryEn }
    }
}
