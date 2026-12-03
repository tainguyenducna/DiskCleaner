import Foundation

/// Finds items for the cleanup screen: paths from `rules.json`, simulators and the Trash.
struct CleanupScanner: Sendable {
    let rules: Rules
    let pathGuard: PathGuard
    private let home: String

    init(rules: Rules, home: String = NSHomeDirectory()) {
        self.rules = rules
        self.home = home
        pathGuard = PathGuard(rules: rules, home: home)
    }

    func scan() async -> [CleanItem] {
        async let fixed = scanFixedItems()
        async let simulators = SimulatorService.scan()
        async let trash = scanTrash()

        var folders: [CleanItem] = []
        await withTaskGroup(of: [CleanItem].self) { group in
            for folderScan in rules.folderScans {
                group.addTask { await scanFolder(folderScan) }
            }
            for await items in group {
                folders += items
            }
        }

        let all = await fixed + folders + simulators + [trash].compactMap { $0 }
        var seen = Set<String>()
        return all.filter { seen.insert($0.id).inserted }
    }

    // MARK: - Paths from rules.json

    func scanFixedItems() async -> [CleanItem] {
        let fileManager = FileManager.default
        let entries = rules.fixedItems
            .map { ($0, URL(fileURLWithPath: $0.path.expandingTilde)) }
            .filter { fileManager.fileExists(atPath: $0.1.path) && pathGuard.isAllowed($0.1) }
        let sizes = await DiskUsage.sizes(of: entries.map(\.1))

        return entries.compactMap { rule, url in
            let size = sizes[url.path] ?? 0
            guard size > 0 else { return nil }
            return .path(url, title: rule.localizedTitle, category: rule.localizedCategory, group: rule.group, sizeBytes: size,
                         note: rule.localizedNote)
        }
    }

    func scanFolder(_ folderScan: Rules.FolderScan) async -> [CleanItem] {
        let base = URL(fileURLWithPath: folderScan.path.expandingTilde)
        let keys: [URLResourceKey] = [.isSymbolicLinkKey, .contentModificationDateKey]
        guard let children = try? FileManager.default.contentsOfDirectory(
            at: base, includingPropertiesForKeys: keys, options: []
        ) else { return [] }

        let hiddenOnly = folderScan.hiddenOnly ?? false
        let skipPatterns = folderScan.skip ?? []
        let candidates = children.filter { url in
            let name = url.lastPathComponent
            guard name != ".DS_Store", name != ".localized", name.hasPrefix(".") == hiddenOnly else { return false }
            if (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true { return false }
            if skipPatterns.contains(where: { fnmatch($0, name, 0) == 0 }) { return false }
            return pathGuard.isAllowed(url)
        }

        let sizes = await DiskUsage.sizes(of: candidates)
        let minimum = Int64(folderScan.minSizeMB ?? 0) * 1_048_576
        let newest = folderScan.keepNewest == true ? candidates.max { modificationDate($0) < modificationDate($1) } : nil

        return candidates.compactMap { url in
            let size = sizes[url.path] ?? 0
            guard size > 0, size >= minimum else { return nil }
            let isNewest = url == newest
            return .path(
                url,
                title: url.lastPathComponent,
                category: folderScan.localizedCategory,
                group: isNewest ? .review : folderScan.group,
                sizeBytes: size,
                note: isNewest ? L("Bản mới nhất – Xcode sẽ tải lại khi cắm thiết bị chạy bản này", "Newest version – Xcode downloads it again when a device on it is plugged in") : nil
            )
        }
    }

    private func modificationDate(_ url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
    }

    // MARK: - Trash

    private func scanTrash() async -> CleanItem? {
        let trash = URL(fileURLWithPath: home).appendingPathComponent(".Trash")
        let base = CleanItem(
            id: "trash",
            title: L("Thùng rác", "Trash"),
            detail: "~/.Trash",
            category: L("Hệ thống", "System"),
            group: .review,
            sizeBytes: 0,
            action: .file(.emptyFolder(trash))
        )

        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: trash, includingPropertiesForKeys: nil, options: []
        ) else {
            var item = base
            item.note = L("Cần cấp Full Disk Access cho DiskCleaner để đọc Thùng rác", "DiskCleaner needs Full Disk Access to read the Trash")
            item.isAccessible = false
            return item
        }
        guard !contents.isEmpty else { return nil }

        let total = await DiskUsage.sizes(of: contents).values.reduce(0, +)
        return CleanItem(
            id: base.id, title: base.title, detail: base.detail, category: base.category,
            group: base.group, sizeBytes: total, action: base.action,
            note: L("Xóa vĩnh viễn \(contents.count) mục trong Thùng rác", "Permanently delete \(contents.count) items in the Trash")
        )
    }
}
