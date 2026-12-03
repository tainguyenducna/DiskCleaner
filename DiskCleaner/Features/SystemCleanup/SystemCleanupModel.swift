import Foundation
import Observation

@MainActor
@Observable
final class SystemCleanupModel {
    private(set) var items: [CleanItem] = []
    var selection: Set<String> = []
    private(set) var isScanning = false
    private(set) var isCleaning = false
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
        isCleaning = true

        let remover = FileRemover(pathGuard: PathGuard(rules: rules))
        let outcome = await OperationRunner.run(targets, id: \.id, title: \.title) { item in
            try await Self.perform(item.action, with: remover)
        }

        selection.removeAll()
        isCleaning = false
        await scan()
        report = outcome.report
    }

    func eraseSimulator(_ item: CleanItem) async {
        guard let udid = item.simulatorUDID, !isCleaning else { return }
        guard !DemoMode.isOn else { report = DemoMode.blockedReport; return }
        isCleaning = true
        var outcome = await OperationRunner.run([item], id: \.id, title: \.title) { _ in
            try await SimulatorService.erase(udid: udid)
        }
        outcome.freedBytes = nil
        isCleaning = false
        await scan()
        report = outcome.report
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
