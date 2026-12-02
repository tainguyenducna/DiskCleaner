import Foundation

/// Scan configuration, loaded from `rules.json` so the list can be changed without editing code.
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
    }

    static let empty = Rules(protectedPaths: [], fixedItems: [], folderScans: [])
}
