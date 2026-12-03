import AppKit
import Observation

enum AppSort: String, CaseIterable, Identifiable {
    case size, name, lastUsed

    var id: String { rawValue }

    var title: String {
        switch self {
        case .size: L("Dung lượng", "Size")
        case .name: L("Tên", "Name")
        case .lastUsed: L("Lần mở cuối", "Last opened")
        }
    }
}

enum AppFilter: String, CaseIterable, Identifiable {
    case all, running, large, rarelyUsed, appStore

    /// L("Trên 1 GB", "Over 1 GB"): app and data together.
    static let largeBytes: Int64 = 1_000_000_000

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: L("Tất cả", "All")
        case .running: L("Đang chạy", "Running")
        case .large: L("Trên 1 GB", "Over 1 GB")
        case .rarelyUsed: L("Ít dùng", "Rarely used")
        case .appStore: "App Store"
        }
    }

    func matches(_ app: InstalledApp, isRunning: Bool) -> Bool {
        switch self {
        case .all: true
        case .running: isRunning
        case .large: app.totalSize >= Self.largeBytes
        case .rarelyUsed: app.isRarelyUsed
        case .appStore: app.isAppStore
        }
    }
}

@MainActor
@Observable
final class UninstallerModel {
    private(set) var apps: [InstalledApp] = []
    private(set) var leftovers: [LeftoverGroup] = []
    private(set) var isScanning = false
    /// What a deletion is doing, shown over both screens of this model; `nil` when idle.
    private(set) var activity: String?
    var isWorking: Bool { activity != nil }
    private(set) var hasScanned = false
    private(set) var scannedAt: Date?
    var report: OperationReport?

    var selectedAppID: String? {
        didSet { if selectedAppID != oldValue { resetFileSelection() } }
    }
    /// Paths of the selected app's files to delete, including the bundle.
    var fileSelection: Set<String> = []
    var leftoverSelection: Set<String> = []
    var searchText = ""
    var sort: AppSort = .size
    var filter: AppFilter = .all

    private var rules = Rules.empty
    /// Kept up to date from NSWorkspace notifications so the "running" badge refreshes on its own.
    private var runningBundleIDs: Set<String> = []
    private var observers: [NSObjectProtocol] = []

    init() {
        refreshRunningApps()
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refreshRunningApps() }
            })
        }
    }

    private func refreshRunningApps() {
        guard !DemoMode.isOn else { runningBundleIDs = Self.demoRunningBundleIDs; return }
        runningBundleIDs = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
    }

    var selectedApp: InstalledApp? { apps.first { $0.id == selectedAppID } }

    /// Apps the search box lets through, before the filter chips.
    private var searchedApps: [InstalledApp] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return apps }
        return apps.filter { app in
            app.name.localizedCaseInsensitiveContains(query) || app.bundleID.localizedCaseInsensitiveContains(query)
        }
    }

    /// Number shown on a filter chip: what the list would show with that chip.
    func count(for filter: AppFilter) -> Int {
        searchedApps.filter { filter.matches($0, isRunning: isRunning($0)) }.count
    }

    var visibleApps: [InstalledApp] {
        let filtered = searchedApps.filter { filter.matches($0, isRunning: isRunning($0)) }
        return filtered.sorted { lhs, rhs in
            switch sort {
            case .size: lhs.totalSize > rhs.totalSize
            case .name: lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            case .lastUsed: (lhs.lastUsed ?? .distantPast) < (rhs.lastUsed ?? .distantPast)
            }
        }
    }

    var selectedFiles: [RelatedFile] {
        selectedApp?.allFiles.filter { fileSelection.contains($0.id) } ?? []
    }

    var selectedLeftovers: [LeftoverGroup] { leftovers.filter { leftoverSelection.contains($0.id) } }
    var leftoversSize: Int64 { leftovers.reduce(0) { $0 + $1.sizeBytes } }

    func isRunning(_ app: InstalledApp) -> Bool {
        runningBundleIDs.contains(app.bundleID)
    }

    func quit(_ app: InstalledApp) {
        guard !DemoMode.isOn else { report = DemoMode.blockedReport; return }
        NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID).forEach { $0.terminate() }
    }

    // MARK: - Selection

    /// Everything matched by bundle ID; uncertain matches are left for the user to tick.
    func resetFileSelection() {
        fileSelection = Set(selectedApp?.allFiles.filter { !$0.isUncertain }.map(\.id) ?? [])
    }

    /// Keeps the app and selects only its data, like "Reset" in other uninstallers.
    func selectDataOnly() {
        guard let app = selectedApp else { return }
        fileSelection = Set(app.files.filter { !$0.isUncertain }.map(\.id))
    }

    func selectCachesOnly() {
        guard let app = selectedApp else { return }
        fileSelection = Set(app.files.filter { $0.kind.removesPermanently }.map(\.id))
    }

    // MARK: - Scan

    func scan() async {
        guard !isScanning else { return }
        isScanning = true
        defer { isScanning = false }

        rules = RulesStore.load().rules
        refreshRunningApps()
        if DemoMode.isOn {
            apps = Self.demoApps()
            leftovers = Self.demoLeftovers().sorted { $0.sizeBytes > $1.sizeBytes }
        } else {
            let scanner = AppScanner(pathGuard: PathGuard(rules: rules), runningBundleIDs: runningBundleIDs)
            let result = await Task.detached(priority: .userInitiated) { await scanner.scan() }.value
            apps = result.apps
            leftovers = result.leftovers.sorted { $0.sizeBytes > $1.sizeBytes }
        }
        leftoverSelection.formIntersection(leftovers.map(\.id))
        if selectedApp == nil { selectedAppID = visibleApps.first?.id }
        resetFileSelection()
        hasScanned = true
        scannedAt = Date()
    }

    // MARK: - Delete

    /// Deletes the selected files of the selected app. Uninstalls it when the bundle is selected.
    func removeSelectedFiles() async {
        guard let app = selectedApp, !isWorking else { return }
        let targets = selectedFiles
        guard !targets.isEmpty else { return }
        guard !DemoMode.isOn else { report = DemoMode.blockedReport; return }

        refreshRunningApps()
        if isRunning(app) {
            report = .failure(app.name, L("App đang chạy. Thoát app rồi thử lại.", "The app is running. Quit it and try again."))
            return
        }

        let isUninstall = targets.contains { $0.kind == .bundle }
        let outcome = await perform(targets, activity: isUninstall
            ? L("Đang gỡ cài đặt \(app.name)…", "Uninstalling \(app.name)…")
            : L("Đang xóa \(targets.count) mục…", "Deleting \(targets.count) items…"))
        let done = outcome.succeeded
        if done.contains(app.url.path) {
            apps.removeAll { $0.id == app.id }
            selectedAppID = visibleApps.first?.id
        } else if let index = apps.firstIndex(where: { $0.id == app.id }) {
            apps[index].files.removeAll { done.contains($0.id) }
            resetFileSelection()
        }
        report = outcome.report
    }

    func removeSelectedLeftovers() async {
        let groups = selectedLeftovers
        guard !groups.isEmpty, !isWorking else { return }
        guard !DemoMode.isOn else { report = DemoMode.blockedReport; return }

        let files = groups.flatMap(\.files)
        let outcome = await perform(files, activity: L("Đang xóa \(files.count) mục…", "Deleting \(files.count) items…"))
        let done = outcome.succeeded
        for index in leftovers.indices.reversed() {
            leftovers[index].files.removeAll { done.contains($0.id) }
            if leftovers[index].files.isEmpty { leftovers.remove(at: index) }
        }
        leftoverSelection.formIntersection(leftovers.map(\.id))
        report = outcome.report
    }

    private func perform(_ files: [RelatedFile], activity: String) async -> OperationRunner.Outcome {
        self.activity = activity
        defer { self.activity = nil }
        let remover = FileRemover(pathGuard: PathGuard(rules: rules))
        return await OperationRunner.run(files, id: \.id, title: { $0.url.path.abbreviatingHome }) { file in
            try await remover.perform(file.operation)
        }
    }
}
