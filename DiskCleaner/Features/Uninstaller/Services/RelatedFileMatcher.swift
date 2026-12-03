import AppKit

/// Decides, for each `~/Library` entry, which installed app it belongs to, or whether it is left
/// over from an app that is gone. Pure logic apart from `SystemChecks`, so it can be unit tested.
///
/// An entry belongs to an app when its name starts with the app's bundle ID (or the ID of a helper
/// bundled inside the app), after dropping a team-ID / `group.` prefix and the file extension.
/// When several IDs match, the longest wins, so `com.google.Chrome.canary` is not given to Chrome.
/// Matches by app name or vendor prefix are kept but marked.
struct RelatedFileMatcher {
    /// Lookups that ask the system, replaced in tests.
    struct SystemChecks {
        /// Launch Services knows an app with this bundle ID outside the Trash.
        var isAppKnown: (String) -> Bool
        /// The program a LaunchAgent plist starts is still on disk.
        var launchAgentProgramExists: (URL) -> Bool

        static let live = SystemChecks(
            isAppKnown: { id in
                guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return false }
                return !url.path.contains("/.Trash/")
            },
            launchAgentProgramExists: { plistURL in
                guard let plist = NSDictionary(contentsOf: plistURL) else { return true }
                let program = (plist["Program"] as? String) ?? (plist["ProgramArguments"] as? [String])?.first
                guard let program else { return true }
                return FileManager.default.fileExists(atPath: program.expandingTilde)
            }
        )
    }

    struct Result {
        var apps: [InstalledApp]
        var leftovers: [LeftoverGroup]
    }

    let catalog: AppCatalog
    var checks: SystemChecks = .live

    /// Kinds where a folder named after the app (e.g. `Application Support/Slack`) is common.
    static let nameMatchKinds: Set<RelatedFileKind> = [.appSupport, .caches, .logs, .webData]
    static let cacheLikeKinds: Set<RelatedFileKind> = [.caches, .logs, .webData]
    /// IDs owned by macOS itself. `is.workflow.*` belongs to Shortcuts.
    static let systemIDPrefixes = ["com.apple.", "is.workflow."]

    func match(_ entries: [LibraryEntry]) -> Result {
        var apps = catalog.apps
        let owners = catalog.owners
        var leftoverFiles: [String: [RelatedFile]] = [:]
        var leftoverNames: [String: String] = [:]

        for entry in entries {
            let id = Self.normalizedID(entry.name)
            let comps = id.split(separator: ".").map(String.init)
            let lowered = comps.map { $0.lowercased() }

            // 1. Bundle ID (or a longer ID that starts with it): longest match wins.
            if let owner = Self.longestOwner(lowered, in: owners) {
                if case .app(let index) = owner {
                    apps[index].files.append(RelatedFile(url: entry.url, kind: entry.kind))
                }
                continue
            }
            // 2. Folder named exactly like one app, e.g. `Application Support/Code`.
            if Self.nameMatchKinds.contains(entry.kind),
               let index = catalog.nameOwners[(entry.name as NSString).deletingPathExtension.lowercased()] {
                apps[index].files.append(RelatedFile(url: entry.url, kind: entry.kind, match: .appName))
                continue
            }
            // 3. Vendor prefix such as `group.com.shazam` for `com.shazam.mac.Shazam`.
            if comps.count >= 2 {
                let prefix = lowered.joined(separator: ".") + "."
                let related = owners.filter { $0.key.hasPrefix(prefix) }
                if !related.isEmpty {
                    let indexes = Set(related.values.compactMap(\.appIndex))
                    if indexes.count == 1, related.values.allSatisfy({ $0.appIndex != nil }), let index = indexes.first {
                        apps[index].files.append(RelatedFile(url: entry.url, kind: entry.kind, match: .vendor))
                    }
                    continue
                }
            }
            // 4. Nothing installed claims it.
            if isLeftover(entry, id: id, comps: lowered) {
                let key = lowered.joined(separator: ".")
                leftoverFiles[key, default: []].append(RelatedFile(url: entry.url, kind: entry.kind))
                leftoverNames[key] = leftoverNames[key] ?? id
            }
        }

        let leftovers = Self.groupLeftovers(leftoverFiles, names: leftoverNames).compactMap { group -> LeftoverGroup? in
            // Caches of command-line tools and frameworks (SwiftPM, Sentry…) look the same as an
            // uninstalled app's caches. They are handled by the cleanup screen, so only groups with
            // app data are listed here.
            guard group.files.contains(where: { !Self.cacheLikeKinds.contains($0.kind) }) else { return nil }
            var group = group
            group.sameVendorApp = Self.sameVendorApp(group.id, apps: apps, owners: owners)
            return group
        }
        return Result(apps: apps, leftovers: leftovers)
    }

    // MARK: - Names

    /// `6N38VWS5BX.ru.keepcoder.Telegram` → `ru.keepcoder.Telegram`,
    /// `com.foo.App.798F1C0B-174C-5E21-BFF0-A86CA31125C9.plist` → `com.foo.App`.
    static func normalizedID(_ name: String) -> String {
        var base = name
        for ext in [".plist", ".savedState", ".binarycookies", ".lockfile"] where base.lowercased().hasSuffix(ext.lowercased()) {
            base = String(base.dropLast(ext.count))
        }
        var comps = base.split(separator: ".").map(String.init)
        if let last = comps.last, comps.count > 2, isHostSuffix(last) {
            comps.removeLast()
        }
        if let first = comps.first, comps.count > 2, isTeamID(first) || first == "group" || first == "groups" {
            comps.removeFirst()
        }
        if let first = comps.first, comps.count > 2, first == "group" || first == "groups" {
            comps.removeFirst()
        }
        return comps.joined(separator: ".")
    }

    /// Team IDs are 10 upper-case letters and digits, e.g. `BQR82RBBHL`.
    private static func isTeamID(_ text: String) -> Bool {
        text.count == 10 && text.allSatisfy { $0.isNumber || ($0.isUppercase && $0.isASCII) }
    }

    /// ByHost files end with the hardware UUID or a 12-digit hex host ID.
    private static func isHostSuffix(_ text: String) -> Bool {
        UUID(uuidString: text) != nil || (text.count == 12 && text.allSatisfy(\.isHexDigit))
    }

    static func longestOwner(_ comps: [String], in owners: [String: BundleOwner]) -> BundleOwner? {
        guard comps.count >= 2 else { return nil }
        for length in stride(from: comps.count, through: 2, by: -1) {
            if let owner = owners[comps[0..<length].joined(separator: ".")] { return owner }
        }
        return nil
    }

    // MARK: - Leftovers

    private func isLeftover(_ entry: LibraryEntry, id: String, comps: [String]) -> Bool {
        // Only names that look like bundle IDs (`com.vendor.app`) can be traced to an app.
        let lowered = id.lowercased()
        // Folders in Containers are always bundle IDs; elsewhere two parts (`io.sentry`) are too vague.
        let minParts = entry.kind == .containers || entry.kind == .groupContainers ? 2 : 3
        guard comps.count >= minParts,
              let tld = comps.first, (2...6).contains(tld.count), tld.allSatisfy(\.isLetter),
              !Self.systemIDPrefixes.contains(where: { lowered.hasPrefix($0) })
        else { return false }

        // Launch Services knows apps outside /Applications too (Downloads, build folders…).
        if checks.isAppKnown(id) { return false }
        if entry.kind == .launchAgents, checks.launchAgentProgramExists(entry.url) { return false }
        return true
    }

    /// Merges `com.foo.app.helper` into `com.foo.app` when both are leftovers.
    static func groupLeftovers(_ filesByID: [String: [RelatedFile]], names: [String: String]) -> [LeftoverGroup] {
        var groups: [LeftoverGroup] = []
        for id in filesByID.keys.sorted(by: { $0.count < $1.count }) {
            let files = filesByID[id] ?? []
            if let index = groups.firstIndex(where: { id.hasPrefix($0.id + ".") }) {
                groups[index].files += files
            } else {
                groups.append(LeftoverGroup(id: id, displayName: names[id] ?? id, files: files))
            }
        }
        return groups
    }

    /// `com.microsoft.office` → "Microsoft Excel, Microsoft PowerPoint" when those are installed.
    static func sameVendorApp(_ id: String, apps: [InstalledApp], owners: [String: BundleOwner]) -> String? {
        let comps = id.split(separator: ".")
        guard comps.count >= 2 else { return nil }
        let vendor = comps.prefix(2).joined(separator: ".") + "."
        let names = apps.filter { $0.bundleID.lowercased().hasPrefix(vendor) }.map(\.name).sorted()
        if !names.isEmpty {
            return names.prefix(2).joined(separator: ", ") + (names.count > 2 ? "…" : "")
        }
        return owners.keys.contains { $0.hasPrefix(vendor) } ? L("một app đang cài", "an installed app") : nil
    }
}
