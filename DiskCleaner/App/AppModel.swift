import Foundation
import Observation

struct CleanReport: Identifiable {
    struct Failure: Identifiable {
        let id = UUID()
        let title: String
        let message: String
    }

    let id = UUID()
    let cleanedCount: Int
    let freedBytes: Int64?
    let failures: [Failure]
}

@MainActor
@Observable
final class AppModel {
    private(set) var items: [CleanItem] = []
    var selection: Set<String> = []
    private(set) var isScanning = false
    private(set) var isCleaning = false
    private(set) var freeSpace: Int64?
    private(set) var rulesError: String?
    var report: CleanReport?

    private var rules = Rules.empty
    private var hasScanned = false

    var selectedItems: [CleanItem] { items.filter { selection.contains($0.id) } }
    var selectedSize: Int64 { selectedItems.reduce(0) { $0 + $1.sizeBytes } }
    var needsFullDiskAccess: Bool { items.contains { !$0.isAccessible } }

    func items(in group: CleanGroup) -> [CleanItem] {
        items.filter { $0.group == group }
    }

    func setSelected(_ selected: Bool, for group: CleanGroup) {
        let ids = items(in: group).filter(\.isAccessible).map(\.id)
        if selected {
            selection.formUnion(ids)
        } else {
            selection.subtract(ids)
        }
    }

    func scanIfNeeded() async {
        guard !hasScanned else { return }
        await scan()
    }

    func scan() async {
        guard !isScanning else { return }
        isScanning = true
        defer { isScanning = false }

        let loaded = RulesStore.load()
        rules = loaded.rules
        rulesError = loaded.error

        let scanner = Scanner(rules: rules)
        let result = await Task.detached(priority: .userInitiated) { await scanner.scan() }.value
        items = result.sorted { $0.sizeBytes > $1.sizeBytes }
        selection.formIntersection(items.map(\.id))
        freeSpace = DiskUsage.freeSpace()
        hasScanned = true
    }

    func cleanSelected() async {
        let targets = selectedItems.sorted { $0.runsFirst && !$1.runsFirst }
        guard !targets.isEmpty, !isCleaning else { return }
        isCleaning = true

        let before = DiskUsage.freeSpace()
        let cleaner = Cleaner(pathGuard: PathGuard(rules: rules))
        var failures: [CleanReport.Failure] = []
        for item in targets {
            do {
                try await cleaner.perform(item.action)
            } catch {
                failures.append(.init(title: item.title, message: error.localizedDescription))
            }
        }

        selection.removeAll()
        isCleaning = false
        await scan()

        let freed = before.flatMap { old in freeSpace.map { $0 - old } }
        report = CleanReport(cleanedCount: targets.count - failures.count, freedBytes: freed, failures: failures)
    }

    func eraseSimulator(_ item: CleanItem) async {
        guard let udid = item.simulatorUDID, !isCleaning else { return }
        isCleaning = true
        var failures: [CleanReport.Failure] = []
        do {
            try await Cleaner(pathGuard: PathGuard(rules: rules)).eraseSimulator(udid: udid)
        } catch {
            failures.append(.init(title: item.title, message: error.localizedDescription))
        }
        isCleaning = false
        await scan()
        report = CleanReport(cleanedCount: failures.isEmpty ? 1 : 0, freedBytes: nil, failures: failures)
    }

    func resetRules() async {
        RulesStore.resetToDefault()
        await scan()
    }
}
