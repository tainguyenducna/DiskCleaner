import Foundation
import Observation

@MainActor
@Observable
final class SystemCleanupModel {
    enum Activity {
        case deleting(count: Int)
        case erasing
        case refreshing

        var title: String {
            switch self {
            case .deleting(let count): L("Đang xóa \(count) mục…", "Deleting \(count) items…")
            case .erasing: L("Đang xóa dữ liệu simulator…", "Erasing the simulator…")
            case .refreshing: L("Đang cập nhật danh sách…", "Updating the list…")
            }
        }
    }

    private(set) var items: [CleanItem] = []
    var selection: Set<String> = []
    private(set) var isScanning = false
    /// What the screen is busy with after the user confirmed a deletion, `nil` otherwise. Lasts
    /// until the rescan that follows has finished, so the old list is never shown as current.
    private(set) var activity: Activity?
    var isCleaning: Bool { activity != nil }
    private(set) var freeSpace: Int64?
    private(set) var rulesError: String?
    var report: OperationReport?

    private var rules = Rules.empty
    /// Nothing is scanned until the user presses "Quét".
    private(set) var hasScanned = false
    private(set) var scannedAt: Date?

    var selectedItems: [CleanItem] { items.filter { selection.contains($0.id) } }
    var selectedSize: Int64 { selectedItems.reduce(0) { $0 + $1.sizeBytes } }
    var needsFullDiskAccess: Bool { items.contains { !$0.isAccessible } }
    /// Items a checkbox can tick: those DiskCleaner can read.
    var selectableCount: Int { items.filter(\.isAccessible).count }

    func setAllSelected(_ selected: Bool) {
        selection = selected ? Set(items.filter(\.isAccessible).map(\.id)) : []
    }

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

    func scan() async {
        guard !isScanning else { return }
        isScanning = true
        defer { isScanning = false }

        if DemoMode.isOn {
            items = Self.demoItems()
            freeSpace = Self.demoFreeSpace
            hasScanned = true
            scannedAt = Date()
            return
        }

        let loaded = RulesStore.load()
        rules = loaded.rules
        rulesError = loaded.error

        let scanner = CleanupScanner(rules: rules)
        let result = await Task.detached(priority: .userInitiated) { await scanner.scan() }.value
        items = result.sorted { $0.sizeBytes > $1.sizeBytes }
        selection.formIntersection(items.map(\.id))
        freeSpace = DiskUsage.freeSpace()
        hasScanned = true
        scannedAt = Date()
    }

    func cleanSelected() async {
        // Emptying the Trash must run before anything is moved into it.
        let targets = selectedItems.sorted { $0.runsFirst && !$1.runsFirst }
        guard !targets.isEmpty, !isCleaning else { return }
        guard !DemoMode.isOn else { report = DemoMode.blockedReport; return }
        activity = .deleting(count: targets.count)

        let remover = FileRemover(pathGuard: PathGuard(rules: rules))
        let outcome = await OperationRunner.run(targets, id: \.id, title: \.title) { item in
            try await Self.perform(item.action, with: remover)
        }

        // Gone at once, whatever the rescan below takes.
        items.removeAll { outcome.succeeded.contains($0.id) }
        selection.removeAll()
        await refreshAfterChange()
        report = outcome.report
    }

    func eraseSimulator(_ item: CleanItem) async {
        guard let udid = item.simulatorUDID, !isCleaning else { return }
        guard !DemoMode.isOn else { report = DemoMode.blockedReport; return }
        activity = .erasing
        var outcome = await OperationRunner.run([item], id: \.id, title: \.title) { _ in
            try await SimulatorService.erase(udid: udid)
        }
        outcome.freedBytes = nil
        await refreshAfterChange()
        report = outcome.report
    }

    /// Rescans with the screen still covered, then uncovers it.
    private func refreshAfterChange() async {
        activity = .refreshing
        await scan()
        activity = nil
    }

    func resetRules() async {
        RulesStore.resetToDefault()
        await scan()
    }

    private static func perform(_ action: CleanAction, with remover: FileRemover) async throws {
        switch action {
        case .file(let operation): try await remover.perform(operation)
        case .deleteSimulator(let udid): try await SimulatorService.deleteSimulator(udid: udid)
        case .deleteRuntime(let identifier): try await SimulatorService.deleteRuntime(identifier: identifier)
        }
    }
}
