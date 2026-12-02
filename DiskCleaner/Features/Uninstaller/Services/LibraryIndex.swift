import Foundation

/// A direct child of one of the `~/Library` folders where apps keep data.
struct LibraryEntry: Sendable {
    let url: URL
    let name: String
    let kind: RelatedFileKind

    init(url: URL, kind: RelatedFileKind) {
        self.url = url
        self.name = url.lastPathComponent
        self.kind = kind
    }
}

enum LibraryIndex {
    static let locations: [(path: String, kind: RelatedFileKind)] = [
        ("Application Support", .appSupport),
        ("Caches", .caches),
        ("Preferences", .preferences),
        ("Preferences/ByHost", .preferences),
        ("Containers", .containers),
        ("Group Containers", .groupContainers),
        ("Application Scripts", .containers),
        ("Saved Application State", .savedState),
        ("Logs", .logs),
        ("HTTPStorages", .webData),
        ("WebKit", .webData),
        ("Cookies", .webData),
        ("LaunchAgents", .launchAgents),
    ]

    /// Entries the `PathGuard` allows, without symlinks.
    static func entries(pathGuard: PathGuard, home: String = NSHomeDirectory()) -> [LibraryEntry] {
        let library = URL(fileURLWithPath: home).appendingPathComponent("Library")
        var entries: [LibraryEntry] = []
        for location in locations {
            let folder = library.appendingPathComponent(location.path)
            let children = (try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: [.isSymbolicLinkKey]
            )) ?? []
            for child in children {
                let name = child.lastPathComponent
                // `Preferences/ByHost` is listed on its own; skip the folder inside `Preferences`.
                guard name != ".DS_Store", name != ".localized", name != "ByHost",
                      !child.isSymlink, pathGuard.isAllowed(child)
                else { continue }
                entries.append(LibraryEntry(url: child, kind: location.kind))
            }
        }
        return entries
    }
}
