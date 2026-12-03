import AppKit
import Observation

@MainActor
@Observable
final class SimulatorFoldersModel {
    enum Scope: String, CaseIterable, Identifiable {
        case files, apps, all

        var id: String { rawValue }
        var title: String {
            switch self {
            case .files: L("App Tệp", "Files app")
            case .apps: L("Documents của app", "App Documents")
            case .all: L("Tất cả", "All")
            }
        }
    }

    /// A drop whose files already exist in the target folder, waiting for the user's choice.
    struct PendingDrop: Identifiable {
        let id = UUID()
        let sources: [URL]
        let folder: SimulatorFolder
        let conflicts: [URL]
    }

    /// A folder about to be created, waiting for its name.
    struct PendingCreate: Identifiable {
        let id = UUID()
        let parent: SimulatorFolder
    }

    /// Result of the last copy or folder creation, shown in a banner.
    struct Notice: Identifiable {
        let id = UUID()
        let text: String
        /// Selected in Finder by "Hiện trong Finder".
        let reveal: [URL]
    }

    struct DeviceSection: Identifiable {
        var id: String { device.id }
        let device: SimulatorDevice
        let folders: [SimulatorFolder]
        /// "On My iPad" of this simulator, `nil` when the Files app was never opened on it.
        let localStorage: SimulatorFolder?

        /// Nothing to copy into yet: only the "On My iPad" row, or not even that.
        var needsFolder: Bool { folders.allSatisfy { $0.isInFilesApp && $0.isRoot } }
    }

    private(set) var devices: [SimulatorDevice] = []
    private(set) var folders: [SimulatorFolder] = []
    private(set) var isScanning = false
    private(set) var hasScanned = false
    private(set) var isCopying = false
    /// Simulators whose Files app is being started to create "On My iPhone/iPad".
    private(set) var preparingDeviceIDs: Set<String> = []
    var pendingDrop: PendingDrop?
    var pendingCreate: PendingCreate?
    var newFolderName = ""
    var notice: Notice?
    var report: OperationReport?

    let developerRoot = SimulatorFolderScanner.defaultRoot()
    private let copier = SimulatorFileCopier.live()

    func scan() async {
        guard !isScanning else { return }
        isScanning = true
        defer { isScanning = false }

        if DemoMode.isOn {
            (devices, folders) = Self.demoData(developerRoot: developerRoot)
            hasScanned = true
            return
        }
        let scanner = SimulatorFolderScanner(developerRoot: developerRoot)
        let result = await Task.detached(priority: .userInitiated) { scanner.scan() }.value
        devices = result.devices
        folders = result.folders
        hasScanned = true
    }

    /// Each simulator's own colour: handed out in UDID order so that, up to the palette size,
    /// no two simulators share one, and a simulator keeps its colour between scans.
    func colors(for device: SimulatorDevice) -> GradientPair {
        Self.colors(for: device, among: devices)
    }

    static func colors(for device: SimulatorDevice, among devices: [SimulatorDevice]) -> GradientPair {
        if device.isBooted { return .running }
        let order = devices.map(\.udid).sorted()
        let index = order.firstIndex(of: device.udid) ?? 0
        return GradientPair.itemPalette[index % GradientPair.itemPalette.count]
    }

    func sections(query: String, scope: Scope) -> [DeviceSection] {
        Self.sections(devices: devices, folders: folders, query: query, scope: scope)
    }

    /// Folders matching `query` in `scope`, grouped by simulator. Simulators that already have a
    /// folder come first, those still waiting for one last; within each part, running ones first,
    /// then the most recently used.
    ///
    /// The "On My iPad" row is shown only for a simulator that has no subfolder there yet:
    /// files always go into a subfolder, so once one exists the root row is just noise.
    /// A simulator whose Files app was never opened gets an empty section (in Files scope) so it
    /// can be told apart from one that does not exist.
    static func sections(devices: [SimulatorDevice], folders: [SimulatorFolder], query: String, scope: Scope) -> [DeviceSection] {
        let byDevice = Dictionary(grouping: folders, by: \.device.id)

        return devices.compactMap { device -> DeviceSection? in
            let all = byDevice[device.id] ?? []
            let localStorage = all.first { $0.isInFilesApp && $0.isRoot }
            let hasSubfolders = all.contains { $0.isInFilesApp && !$0.isRoot }

            let visible = all.filter { folder in
                switch scope {
                case .files: guard folder.isInFilesApp else { return false }
                case .apps: guard !folder.isInFilesApp else { return false }
                case .all: break
                }
                if folder.isInFilesApp && folder.isRoot && hasSubfolders { return false }
                return folder.matches(query)
            }

            if !visible.isEmpty {
                return DeviceSection(device: device, folders: visible, localStorage: localStorage)
            }
            if localStorage == nil, scope != .apps, device.matches(query) {
                return DeviceSection(device: device, folders: [], localStorage: nil)
            }
            return nil
        }
        .sorted { lhs, rhs in
            if lhs.needsFolder != rhs.needsFolder { return rhs.needsFolder }
            if lhs.device.isBooted != rhs.device.isBooted { return lhs.device.isBooted }
            let left = lhs.device.lastUsed ?? .distantPast
            let right = rhs.device.lastUsed ?? .distantPast
            if left != right { return left > right }
            return lhs.device.name.localizedStandardCompare(rhs.device.name) == .orderedAscending
        }
    }

    // MARK: - Create folder

    /// Asks for a name; the simulator's name is suggested for a folder directly in "On My iPad".
    func startCreate(in parent: SimulatorFolder) {
        newFolderName = parent.isRoot && parent.isInFilesApp ? parent.device.name : ""
        pendingCreate = PendingCreate(parent: parent)
    }

    func create(_ pending: PendingCreate) {
        pendingCreate = nil
        guard !DemoMode.isOn else { report = DemoMode.blockedReport; return }
        do {
            let folder = try SimulatorFileCopier.createFolder(named: newFolderName, in: pending.parent.url)
            refresh(pending.parent.device)
            notice = Notice(text: L("Đã tạo \(folder.lastPathComponent) trong \(pending.parent.title) – \(pending.parent.device.name)", "Created \(folder.lastPathComponent) in \(pending.parent.title) – \(pending.parent.device.name)"),
                            reveal: [folder])
        } catch {
            report = .failure(L("Không tạo được thư mục", "Could not create the folder"), error.localizedDescription)
        }
    }

    /// For a simulator without "On My iPhone/iPad": starts its Files app so iOS creates it, then
    /// asks for the name of the first folder.
    func prepareAndCreate(on device: SimulatorDevice) async {
        guard !preparingDeviceIDs.contains(device.id) else { return }
        guard !DemoMode.isOn else { report = DemoMode.blockedReport; return }
        preparingDeviceIDs.insert(device.id)
        defer { preparingDeviceIDs.remove(device.id) }

        do {
            let scanner = SimulatorFolderScanner(developerRoot: developerRoot)
            let storage = try await FilesAppSetup.prepare(device, scanner: scanner)
            refresh(device)
            startCreate(in: storage)
        } catch {
            report = .failure(L("Không tạo được mục \"\(device.localStorageTitle)\" trên \(device.name)", "Could not create \"\(device.localStorageTitle)\" on \(device.name)"), error.localizedDescription)
        }
    }

    // MARK: - Copy

    /// Copies right away, or asks first when some names already exist in the folder.
    func drop(_ sources: [URL], on folder: SimulatorFolder) {
        let sources = sources.filter(\.isFileURL)
        guard !sources.isEmpty, !isCopying else { return }
        guard !DemoMode.isOn else { report = DemoMode.blockedReport; return }
        let conflicts = SimulatorFileCopier.conflicts(sources, in: folder.url)
        if conflicts.isEmpty {
            Task { await copy(sources, to: folder, policy: .keepBoth) }
        } else {
            pendingDrop = PendingDrop(sources: sources, folder: folder, conflicts: conflicts)
        }
    }

    func resolve(_ pending: PendingDrop, policy: SimulatorFileCopier.ConflictPolicy) {
        pendingDrop = nil
        Task { await copy(pending.sources, to: pending.folder, policy: policy) }
    }

    /// Lets the user pick files with an open panel instead of dragging.
    func chooseFiles(for folder: SimulatorFolder) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.prompt = L("Copy vào đây", "Copy Here")
        panel.message = L("Copy vào \(folder.title) – \(folder.device.name)", "Copy into \(folder.title) – \(folder.device.name)")
        guard panel.runModal() == .OK else { return }
        drop(panel.urls, on: folder)
    }

    private func copy(_ sources: [URL], to folder: SimulatorFolder, policy: SimulatorFileCopier.ConflictPolicy) async {
        isCopying = true
        defer { isCopying = false }

        var copied: [URL] = []
        var failures: [OperationReport.Failure] = []
        for source in sources {
            do {
                copied.append(try await copier.copy(source, into: folder.url, policy: policy))
            } catch {
                failures.append(.init(title: source.lastPathComponent, message: error.localizedDescription))
            }
        }

        refresh(folder.device)
        if !copied.isEmpty {
            let what = copied.count == 1 ? copied[0].lastPathComponent : L("\(copied.count) mục", "\(copied.count) items")
            notice = Notice(text: L("Đã copy \(what) vào \(folder.title) – \(folder.device.name)", "Copied \(what) into \(folder.title) – \(folder.device.name)"), reveal: copied)
        }
        if !failures.isEmpty {
            report = OperationReport(succeededCount: copied.count, freedBytes: nil, failures: failures)
        }
    }

    /// Re-reads one simulator's folders (new folder, item counts) without a full scan.
    private func refresh(_ device: SimulatorDevice) {
        let fresh = SimulatorFolderScanner(developerRoot: developerRoot).folders(of: device)
        guard let index = folders.firstIndex(where: { $0.device.id == device.id }) else {
            folders += fresh
            return
        }
        folders.removeAll { $0.device.id == device.id }
        folders.insert(contentsOf: fresh, at: min(index, folders.count))
    }

    // MARK: - Finder

    func open(_ url: URL) {
        NSWorkspace.shared.open(url)
    }

    func reveal(_ notice: Notice) {
        NSWorkspace.shared.activateFileViewerSelecting(notice.reveal)
    }

    func copyPath(_ folder: SimulatorFolder) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(folder.url.path, forType: .string)
    }
}
