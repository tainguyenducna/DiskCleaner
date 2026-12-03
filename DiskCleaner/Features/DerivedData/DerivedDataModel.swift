import AppKit
import Observation

@MainActor
@Observable
final class DerivedDataModel {
    enum QuickSelect {
        case orphaned, stale, all, none
    }

    private(set) var items: [DerivedDataItem] = []
    var selection: Set<String> = []
    private(set) var isScanning = false
    private(set) var isDeleting = false
    private(set) var hasScanned = false
    private(set) var scannedAt: Date?
    private(set) var isXcodeRunning = false
    var report: OperationReport?

    let root = DerivedDataScanner.defaultRoot()
    static let staleDays = 30

    var totalSize: Int64 { items.reduce(0) { $0 + $1.sizeBytes } }
    var projects: [DerivedDataItem] { items.filter(\.isProject) }
    var sharedCaches: [DerivedDataItem] { items.filter { !$0.isProject } }
    var selectedItems: [DerivedDataItem] { items.filter { selection.contains($0.id) } }
    var selectedSize: Int64 { selectedItems.reduce(0) { $0 + $1.sizeBytes } }
    var orphanedCount: Int { items.filter(\.isOrphaned).count }
    /// Matches `select(.stale)`: stale or orphaned.
    var staleCount: Int { items.filter { $0.isStale(days: Self.staleDays) || $0.isOrphaned }.count }

    func scan() async {
        guard !isScanning else { return }
        isScanning = true
        defer { isScanning = false }

        refreshXcodeState()
        if DemoMode.isOn {
            items = demoItems()
        } else {
            let scanner = DerivedDataScanner(root: root)
            items = await Task.detached(priority: .userInitiated) { await scanner.scan() }.value
        }
        selection.formIntersection(items.map(\.id))
        hasScanned = true
        scannedAt = Date()
    }

    func select(_ quick: QuickSelect) {
        switch quick {
        case .orphaned: selection = Set(items.filter(\.isOrphaned).map(\.id))
        case .stale: selection = Set(items.filter { $0.isStale(days: Self.staleDays) || $0.isOrphaned }.map(\.id))
        case .all: selection = Set(items.map(\.id))
        case .none: selection = []
        }
    }

    func refreshXcodeState() {
        guard !DemoMode.isOn else { isXcodeRunning = false; return }
        isXcodeRunning = !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dt.Xcode").isEmpty
    }

    /// Deletes the selected folders for good: build data is rebuilt by Xcode, so the Trash
    /// would only hold on to the space.
    func deleteSelected() async {
        let targets = selectedItems
        guard !targets.isEmpty, !isDeleting else { return }
        guard !DemoMode.isOn else { report = DemoMode.blockedReport; return }
        isDeleting = true
        defer { isDeleting = false }

        // DerivedData stays protected everywhere else; only its contents are opened here.
        let pathGuard = PathGuard(rules: RulesStore.load().rules).openingContents(of: root)
        let remover = FileRemover(pathGuard: pathGuard)
        let outcome = await OperationRunner.run(targets, id: \.id, title: \.name) { item in
            try await remover.perform(.removePermanently(item.url))
        }
        items.removeAll { outcome.succeeded.contains($0.id) }
        selection.subtract(outcome.succeeded)
        report = outcome.report
    }

    func openInXcode(_ item: DerivedDataItem) {
        guard let workspace = item.workspaceURL, !item.isOrphaned else { return }
        NSWorkspace.shared.open(workspace)
    }
}
