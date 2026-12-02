import Foundation

/// Who a bundle ID belongs to.
enum BundleOwner: Equatable, Sendable {
    /// Index into `AppCatalog.apps`, the apps that can be uninstalled.
    case app(Int)
    /// Something that cannot be uninstalled here (system app, running process).
    case other

    var appIndex: Int? {
        if case .app(let index) = self { return index }
        return nil
    }
}

/// Installed apps and the bundle IDs and names they own.
struct AppCatalog: Sendable {
    var apps: [InstalledApp]
    /// Lower-cased bundle IDs of each app and of the helpers inside it.
    var owners: [String: BundleOwner]
    /// Lower-cased names (display, bundle, executable) that belong to exactly one listed app.
    var nameOwners: [String: Int]

    /// Reads `/Applications` and `~/Applications`, including one level of subfolders.
    static func load(pathGuard: PathGuard, runningBundleIDs: Set<String>, home: String = NSHomeDirectory()) -> AppCatalog {
        var apps: [InstalledApp] = []
        var names: [[String]] = []
        var owners: [String: BundleOwner] = [:]

        for url in appBundleURLs(home: home) {
            guard let bundle = Bundle(url: url), let bundleID = bundle.bundleIdentifier else { continue }
            let isListed = pathGuard.isAllowedAppBundle(url)
            let owner: BundleOwner = isListed ? .app(apps.count) : .other
            for id in [bundleID] + embeddedBundleIDs(in: url) {
                owners[id.lowercased()] = owners[id.lowercased()] ?? owner
            }
            if isListed {
                let app = makeApp(url: url, bundle: bundle, bundleID: bundleID)
                apps.append(app)
                let info = bundle.infoDictionary
                names.append([app.name, info?["CFBundleName"] as? String, info?["CFBundleExecutable"] as? String].compactMap { $0 })
            }
        }
        for id in runningBundleIDs where owners[id.lowercased()] == nil {
            owners[id.lowercased()] = .other
        }
        return AppCatalog(apps: apps, owners: owners, nameOwners: uniqueNameOwners(names))
    }

    /// `namesPerApp[i]` are the names of app `i`. Names shorter than 3 characters or shared by
    /// several apps are dropped.
    static func uniqueNameOwners(_ namesPerApp: [[String]]) -> [String: Int] {
        var owners: [String: Set<Int>] = [:]
        for (index, names) in namesPerApp.enumerated() {
            for name in names.map({ $0.lowercased() }) where name.count >= 3 {
                owners[name, default: []].insert(index)
            }
        }
        return owners.compactMapValues { $0.count == 1 ? $0.first : nil }
    }

    // MARK: - Reading bundles

    private static func appBundleURLs(home: String) -> [URL] {
        let fileManager = FileManager.default
        let roots = [
            URL(fileURLWithPath: "/Applications"),
            URL(fileURLWithPath: home).appendingPathComponent("Applications"),
        ]
        var result: [URL] = []
        for root in roots {
            let children = (try? fileManager.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isSymbolicLinkKey])) ?? []
            for child in children where !child.isSymlink {
                if child.pathExtension == "app" {
                    result.append(child)
                } else if child.isDirectory {
                    let nested = (try? fileManager.contentsOfDirectory(at: child, includingPropertiesForKeys: [.isSymbolicLinkKey])) ?? []
                    result += nested.filter { $0.pathExtension == "app" && !$0.isSymlink }
                }
            }
        }
        return result
    }

    /// IDs of login items, extensions and helper apps shipped inside the bundle.
    private static func embeddedBundleIDs(in appURL: URL) -> [String] {
        let contents = appURL.appendingPathComponent("Contents")
        let folders = ["Library/LoginItems", "PlugIns", "Helpers", "Frameworks", "Library/SystemExtensions"]
        var ids: [String] = []
        for folder in folders {
            let children = (try? FileManager.default.contentsOfDirectory(
                at: contents.appendingPathComponent(folder), includingPropertiesForKeys: nil
            )) ?? []
            for child in children where ["app", "appex", "systemextension"].contains(child.pathExtension) {
                if let id = Bundle(url: child)?.bundleIdentifier { ids.append(id) }
            }
        }
        return ids
    }

    private static func makeApp(url: URL, bundle: Bundle, bundleID: String) -> InstalledApp {
        let name = (FileManager.default.displayName(atPath: url.path) as NSString).deletingPathExtension
        let version = bundle.infoDictionary?["CFBundleShortVersionString"] as? String
        let lastUsed = NSMetadataItem(url: url)?.value(forAttribute: "kMDItemLastUsedDate") as? Date
        let receipt = url.appendingPathComponent("Contents/_MASReceipt/receipt")
        return InstalledApp(
            url: url,
            name: name,
            bundleID: bundleID,
            version: version,
            lastUsed: lastUsed,
            isAppStore: FileManager.default.fileExists(atPath: receipt.path)
        )
    }
}

extension URL {
    var isSymlink: Bool {
        (try? resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true
    }

    var isDirectory: Bool {
        (try? resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
    }
}
