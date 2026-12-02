import Foundation

/// Lists the folders inside DerivedData and works out which project each belongs to.
struct DerivedDataScanner: Sendable {
    let root: URL
    /// Replaced in tests.
    var fileExists: @Sendable (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }

    /// Xcode's DerivedData folder: the custom location from Xcode ▸ Settings ▸ Locations when it
    /// is an absolute path, otherwise `~/Library/Developer/Xcode/DerivedData`.
    static func defaultRoot(home: String = NSHomeDirectory()) -> URL {
        let custom = UserDefaults(suiteName: "com.apple.dt.Xcode")?.string(forKey: "IDECustomDerivedDataLocation")
        if let custom, custom.hasPrefix("/") || custom.hasPrefix("~") {
            return URL(fileURLWithPath: custom.expandingTilde, isDirectory: true)
        }
        return URL(fileURLWithPath: home).appendingPathComponent("Library/Developer/Xcode/DerivedData", isDirectory: true)
    }

    /// Items with their sizes, largest first. Empty when the folder does not exist.
    func scan() async -> [DerivedDataItem] {
        let children = (try? FileManager.default.contentsOfDirectory(
            at: root, includingPropertiesForKeys: [.isSymbolicLinkKey, .isDirectoryKey, .contentModificationDateKey]
        )) ?? []
        let folders = children.filter { !$0.lastPathComponent.hasPrefix(".") && !$0.isSymlink && $0.isDirectory }
        let sizes = await DiskUsage.sizes(of: folders)
        return folders
            .map { folder in
                var item = item(for: folder)
                item.sizeBytes = sizes[folder.path] ?? 0
                return item
            }
            .sorted { $0.sizeBytes > $1.sizeBytes }
    }

    /// Reads `info.plist` (`WorkspacePath`, `LastAccessedDate`) of a project folder.
    func item(for folder: URL) -> DerivedDataItem {
        let folderName = folder.lastPathComponent
        let info = (try? Data(contentsOf: folder.appendingPathComponent("info.plist")))
            .flatMap { try? PropertyListSerialization.propertyList(from: $0, format: nil) as? [String: Any] }
        let modified = (try? folder.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate

        if let info {
            let workspace = (info["WorkspacePath"] as? String).map { URL(fileURLWithPath: $0) }
            return DerivedDataItem(
                url: folder,
                name: Self.projectName(folderName: folderName, workspace: workspace),
                kind: .project(workspace: workspace),
                lastAccessed: info["LastAccessedDate"] as? Date ?? modified,
                isOrphaned: workspace.map { !fileExists($0.path) } ?? false
            )
        }
        if Self.looksLikeProjectFolder(folderName) {
            return DerivedDataItem(url: folder, name: Self.projectName(folderName: folderName, workspace: nil),
                                   kind: .project(workspace: nil), lastAccessed: modified, isOrphaned: false)
        }
        return DerivedDataItem(url: folder, name: Self.sharedCacheName(folderName),
                               kind: .sharedCache, lastAccessed: modified, isOrphaned: false)
    }

    // MARK: - Names

    /// `MyApp.xcworkspace` → `MyApp`; without a workspace, `MyApp-abcdefghijklmnopqrstuvwxyzab` → `MyApp`.
    static func projectName(folderName: String, workspace: URL?) -> String {
        if let workspace {
            return workspace.deletingPathExtension().lastPathComponent
        }
        guard let dash = folderName.lastIndex(of: "-") else { return folderName }
        return String(folderName[..<dash])
    }

    /// Xcode names project folders `<Name>-<28 lowercase letters>`.
    static func looksLikeProjectFolder(_ name: String) -> Bool {
        guard let dash = name.lastIndex(of: "-") else { return false }
        let hash = name[name.index(after: dash)...]
        return hash.count == 28 && hash.allSatisfy { $0.isLowercase && $0.isASCII }
    }

    private static let sharedCacheNames = [
        "ModuleCache.noindex": "Module cache",
        "SDKExplicitPrecompiledModules": "SDK precompiled modules",
        "SymbolCache.noindex": "Symbol cache",
        "SDKStatCaches.noindex": "SDK stat cache",
        "CompilationCache.noindex": "Compilation cache",
    ]

    static func sharedCacheName(_ folderName: String) -> String {
        sharedCacheNames[folderName] ?? folderName
    }
}
