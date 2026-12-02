import Foundation

struct Scanner: Sendable {
    let rules: Rules
    let pathGuard: PathGuard

    init(rules: Rules) {
        self.rules = rules
        pathGuard = PathGuard(rules: rules)
    }

    func scan() async -> [CleanItem] {
        async let fixed = scanFixedItems()
        async let simulators = scanSimulatorsAndRuntimes()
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

    private func scanFixedItems() async -> [CleanItem] {
        let fileManager = FileManager.default
        let entries = rules.fixedItems
            .map { ($0, URL(fileURLWithPath: $0.path.expandingTilde)) }
            .filter { fileManager.fileExists(atPath: $0.1.path) && pathGuard.isAllowed($0.1) }
        let sizes = await DiskUsage.sizes(of: entries.map(\.1))

        return entries.compactMap { rule, url in
            let size = sizes[url.path] ?? 0
            guard size > 0 else { return nil }
            return .path(url, title: rule.title, category: rule.category, group: rule.group, sizeBytes: size, note: rule.note)
        }
    }

    private func scanFolder(_ folderScan: Rules.FolderScan) async -> [CleanItem] {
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
                category: folderScan.category,
                group: isNewest ? .review : folderScan.group,
                sizeBytes: size,
                note: isNewest ? "Bản mới nhất – Xcode sẽ tải lại khi cắm thiết bị chạy bản này" : nil
            )
        }
    }

    private func modificationDate(_ url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
    }

    // MARK: - Trash

    private func scanTrash() async -> CleanItem? {
        let trash = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".Trash")
        let base = CleanItem(
            id: "trash",
            title: "Thùng rác",
            detail: "~/.Trash",
            category: "Hệ thống",
            group: .review,
            sizeBytes: 0,
            action: .emptyFolder(trash)
        )

        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: trash, includingPropertiesForKeys: nil, options: []
        ) else {
            var item = base
            item.note = "Cần cấp Full Disk Access cho DiskCleaner để đọc Thùng rác"
            item.isAccessible = false
            return item
        }
        guard !contents.isEmpty else { return nil }

        let total = await DiskUsage.sizes(of: contents).values.reduce(0, +)
        return CleanItem(
            id: base.id, title: base.title, detail: base.detail, category: base.category,
            group: base.group, sizeBytes: total, action: base.action,
            note: "Xóa vĩnh viễn \(contents.count) mục trong Thùng rác"
        )
    }

    // MARK: - Simulators

    private struct DeviceList: Decodable {
        let devices: [String: [Device]]
    }

    private struct Device: Decodable {
        let udid: String
        let name: String
        let state: String
        let isAvailable: Bool?
        let dataPathSize: Int64?
    }

    private struct Runtime: Decodable {
        let identifier: String
        let version: String?
        let build: String?
        let sizeBytes: Int64?
        let runtimeIdentifier: String?
        let lastUsedAt: String?
        let deletable: Bool?
    }

    private func scanSimulatorsAndRuntimes() async -> [CleanItem] {
        async let devicesOutput = Shell.run(Shell.xcrun, ["simctl", "list", "devices", "-j"])
        async let runtimesOutput = Shell.run(Shell.xcrun, ["simctl", "runtime", "list", "-j"])
        let decoder = JSONDecoder()

        var items: [CleanItem] = []
        var deviceCountByRuntime: [String: Int] = [:]

        if let list = try? decoder.decode(DeviceList.self, from: await devicesOutput.stdout) {
            for (runtimeID, devices) in list.devices {
                deviceCountByRuntime[runtimeID] = devices.count
                for device in devices {
                    let unavailable = device.isAvailable == false
                    var note: String?
                    if unavailable {
                        note = "Không dùng được nữa (runtime đã bị xóa)"
                    } else if device.state == "Booted" {
                        note = "Đang chạy – nên tắt trước khi xóa"
                    }
                    items.append(CleanItem(
                        id: "sim:" + device.udid,
                        title: device.name,
                        detail: "\(Self.platformName(runtimeID)) · \(device.udid)",
                        category: "Simulator",
                        group: unavailable ? .safe : .review,
                        sizeBytes: device.dataPathSize ?? 0,
                        action: .deleteSimulator(udid: device.udid),
                        note: note
                    ))
                }
            }
        }

        if let runtimes = try? decoder.decode([String: Runtime].self, from: await runtimesOutput.stdout) {
            for runtime in runtimes.values where runtime.deletable != false {
                let runtimeID = runtime.runtimeIdentifier ?? ""
                let deviceCount = deviceCountByRuntime[runtimeID] ?? 0
                let name = runtimeID.isEmpty ? (runtime.version ?? runtime.identifier) : Self.platformName(runtimeID)
                var detail = runtime.build.map { "Build \($0)" } ?? runtime.identifier
                if let lastUsed = Self.formatDate(runtime.lastUsedAt) {
                    detail += " · dùng lần cuối \(lastUsed)"
                }
                items.append(CleanItem(
                    id: "runtime:" + runtime.identifier,
                    title: "Runtime \(name)",
                    detail: detail,
                    category: "Runtime",
                    group: .review,
                    sizeBytes: runtime.sizeBytes ?? 0,
                    action: .deleteRuntime(identifier: runtime.identifier),
                    note: deviceCount > 0 ? "\(deviceCount) simulator đang dùng runtime này sẽ không chạy được nữa" : nil
                ))
            }
        }

        return items
    }

    /// `com.apple.CoreSimulator.SimRuntime.iOS-27-0` → `iOS 27.0`
    static func platformName(_ runtimeIdentifier: String) -> String {
        let last = runtimeIdentifier.split(separator: ".").last.map(String.init) ?? runtimeIdentifier
        let parts = last.split(separator: "-")
        guard let platform = parts.first, parts.count > 1 else { return last }
        return "\(platform) \(parts.dropFirst().joined(separator: "."))"
    }

    private static func formatDate(_ iso: String?) -> String? {
        guard let iso, let date = ISO8601DateFormatter().date(from: iso) else { return nil }
        return date.formatted(date: .numeric, time: .omitted)
    }
}
