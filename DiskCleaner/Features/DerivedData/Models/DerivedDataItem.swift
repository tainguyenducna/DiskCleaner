import Foundation

/// One folder directly inside DerivedData: a project's build data or a cache shared by all
/// projects.
struct DerivedDataItem: Identifiable, Hashable, Sendable {
    enum Kind: Hashable, Sendable {
        /// `<Project>-<hash>`; `workspace` comes from its `info.plist` when present.
        case project(workspace: URL?)
        /// `ModuleCache.noindex`, `SDKExplicitPrecompiledModules`…: every project rebuilds them.
        case sharedCache
    }

    var id: String { url.path }
    let url: URL
    let name: String
    let kind: Kind
    /// Last time Xcode opened the project, from `info.plist`; folder date otherwise.
    let lastAccessed: Date?
    /// The project file no longer exists (deleted or moved), so this data will never be used.
    let isOrphaned: Bool
    var sizeBytes: Int64 = 0

    var workspaceURL: URL? {
        if case .project(let workspace) = kind { return workspace }
        return nil
    }

    var isProject: Bool { kind != .sharedCache }

    /// Not opened for `days` days.
    func isStale(days: Int = 30, now: Date = Date()) -> Bool {
        guard isProject, let lastAccessed else { return false }
        return lastAccessed < now.addingTimeInterval(-Double(days) * 86_400)
    }
}
