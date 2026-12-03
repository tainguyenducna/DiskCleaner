import Foundation
import Testing
@testable import DiskCleaner

@Suite("SimulatorFolders")
struct SimulatorFoldersTests {
    private static let metadata = ".com.apple.mobile_container_manager.metadata.plist"

    private func writePlist(_ plist: [String: Any], to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: url)
    }

    /// Creates a simulator at `Library/Developer/<setPath>/<udid>` with an "On My iPad" storage.
    @discardableResult
    private func makeDevice(in home: TempHome, setPath: String = "CoreSimulator/Devices", udid: String = UUID().uuidString,
                            name: String, type: String = "iPad-Pro-13-inch-M5", state: Int = 1, deleted: Bool = false) throws -> URL {
        let device = home.url.appendingPathComponent("Library/Developer/\(setPath)/\(udid)")
        try writePlist([
            "UDID": udid, "name": name, "state": state, "isDeleted": deleted,
            "runtime": "com.apple.CoreSimulator.SimRuntime.iOS-26-0",
            "deviceType": "com.apple.CoreSimulator.SimDeviceType.\(type)",
        ], to: device.appendingPathComponent("device.plist"))
        return device
    }

    private func makeLocalStorage(_ device: URL, folders: [String]) throws -> URL {
        let group = device.appendingPathComponent("data/Containers/Shared/AppGroup/\(UUID().uuidString)")
        try writePlist(["MCMMetadataIdentifier": SimulatorFolderScanner.localStorageGroup], to: group.appendingPathComponent(Self.metadata))
        // Another app group with the same storage folder name must be ignored.
        let other = device.appendingPathComponent("data/Containers/Shared/AppGroup/\(UUID().uuidString)")
        try writePlist(["MCMMetadataIdentifier": "group.com.apple.iCloudDrive"], to: other.appendingPathComponent(Self.metadata))
        try FileManager.default.createDirectory(at: other.appendingPathComponent("File Provider Storage/cloud"), withIntermediateDirectories: true)

        let storage = group.appendingPathComponent("File Provider Storage")
        try FileManager.default.createDirectory(at: storage, withIntermediateDirectories: true)
        for folder in folders {
            try FileManager.default.createDirectory(at: storage.appendingPathComponent(folder), withIntermediateDirectories: true)
        }
        return storage
    }

    private func makeApp(_ device: URL, bundleID: String, name: String, documents: [String]) throws {
        let bundle = device.appendingPathComponent("data/Containers/Bundle/Application/\(UUID().uuidString)")
        try writePlist(["MCMMetadataIdentifier": bundleID], to: bundle.appendingPathComponent(Self.metadata))
        try writePlist(["CFBundleDisplayName": name], to: bundle.appendingPathComponent("\(name).app/Info.plist"))

        let data = device.appendingPathComponent("data/Containers/Data/Application/\(UUID().uuidString)")
        try writePlist(["MCMMetadataIdentifier": bundleID], to: data.appendingPathComponent(Self.metadata))
        for folder in ["Documents"] + documents.map({ "Documents/\($0)" }) {
            try FileManager.default.createDirectory(at: data.appendingPathComponent(folder), withIntermediateDirectories: true)
        }
    }

    private func scanner(_ home: TempHome) -> SimulatorFolderScanner {
        SimulatorFolderScanner(developerRoot: home.url.appendingPathComponent("Library/Developer"))
    }

    // MARK: - Scanner

    @Test func findsDevicesInEveryDeviceSet() throws {
        let home = try TempHome()
        try makeDevice(in: home, name: "13inch260")
        try makeDevice(in: home, setPath: "XCTestDevices", name: "Clone 1")
        try makeDevice(in: home, setPath: "Xcode/UserData/Previews/Simulator Devices", name: "Preview iPad")
        try makeDevice(in: home, setPath: "SomeNewTool/Devices", name: "Custom")
        try makeDevice(in: home, name: "Gone", deleted: true)
        // Skipped folders are never walked.
        try makeDevice(in: home, setPath: "Xcode/DerivedData/Fake", name: "Not a simulator")

        let devices = scanner(home).findDevices()
        let sets = Dictionary(uniqueKeysWithValues: devices.map { ($0.name, $0.setName) })
        #expect(Set(sets.keys) == ["13inch260", "Clone 1", "Preview iPad", "Custom"])
        #expect(sets["13inch260"] == .some(nil))
        #expect(sets["Clone 1"] == "Test")
        #expect(sets["Preview iPad"] == "Preview")
        #expect(sets["Custom"] == "SomeNewTool/Devices")
    }

    @Test func readsDevicePlist() throws {
        let home = try TempHome()
        let url = try makeDevice(in: home, udid: "ABC", name: "11inch270", state: 3)
        let device = try #require(scanner(home).device(at: url))
        #expect(device.udid == "ABC")
        #expect(device.runtime == "iOS 26.0")
        #expect(device.isBooted)
        #expect(device.localStorageTitle == "Trên iPad")
    }

    @Test func listsFilesAppFoldersAndAppDocuments() throws {
        let home = try TempHome()
        let url = try makeDevice(in: home, name: "13inch260")
        let storage = try makeLocalStorage(url, folders: ["13inch_m5/certs", ".hidden"])
        try makeApp(url, bundleID: "net.example.App", name: "Example", documents: ["Database"])
        try makeApp(url, bundleID: "com.apple.mobilesafari", name: "Safari", documents: ["x"])
        try FileManager.default.createDirectory(at: storage.appendingPathComponent("Pkg.app"), withIntermediateDirectories: true)

        let scanner = scanner(home)
        let device = try #require(scanner.device(at: url))
        let folders = scanner.folders(of: device)

        let files = folders.filter(\.isInFilesApp)
        #expect(files.map(\.relativePath) == ["", "13inch_m5", "13inch_m5/certs"])
        #expect(files[0].url.standardizedFileURL == storage.standardizedFileURL)
        #expect(files[0].title == "Trên iPad")
        #expect(files[0].itemCount == 2) // 13inch_m5 and Pkg.app, hidden ignored

        let apps = folders.filter { !$0.isInFilesApp }
        #expect(apps.map(\.relativePath) == ["", "Database"])
        #expect(apps.first?.location == .app(bundleID: "net.example.App", name: "Example"))
    }

    @Test func searchMatchesFolderDeviceAndAppIgnoringCase() throws {
        let device = SimulatorDevice(url: URL(fileURLWithPath: "/d"), udid: "U", name: "13inch260", runtime: "iOS 26.0",
                                     deviceType: "iPad", isBooted: false, lastUsed: nil, setName: nil)
        let folder = SimulatorFolder(url: URL(fileURLWithPath: "/d/x"), device: device,
                                     location: .app(bundleID: "net.goodcycle.GooCoiPad", name: "GooCo"),
                                     relativePath: "Chứng chỉ", itemCount: 0)
        #expect(folder.matches(""))
        #expect(folder.matches("13INCH"))
        #expect(folder.matches("chung chi"))
        #expect(folder.matches("gooco 260"))
        #expect(folder.matches("ios 26"))
        #expect(!folder.matches("11inch"))
        #expect(!folder.matches("gooco 270"))
    }

    @Test func scanKeepsDevicesWithoutFilesStorage() throws {
        let home = try TempHome()
        try makeDevice(in: home, name: "New iPhone", type: "iPhone-18-Pro")
        let result = scanner(home).scan()
        #expect(result.devices.map(\.name) == ["New iPhone"])
        #expect(result.folders.isEmpty)
    }

    // MARK: - Sections

    private func device(_ name: String) -> SimulatorDevice {
        SimulatorDevice(url: URL(fileURLWithPath: "/sim/\(name)"), udid: name, name: name, runtime: "iOS 26.0",
                        deviceType: "iPad", isBooted: false, lastUsed: nil, setName: nil)
    }

    private func folder(_ device: SimulatorDevice, _ relative: String, app: Bool = false) -> SimulatorFolder {
        SimulatorFolder(url: device.url.appendingPathComponent(app ? "Documents/\(relative)" : "Files/\(relative)"), device: device,
                        location: app ? .app(bundleID: "net.example.App", name: "Example") : .files,
                        relativePath: relative, itemCount: 0)
    }

    @MainActor
    @Test func filesRootShownOnlyWithoutSubfolders() {
        let withFolder = device("13inch260")
        let empty = device("13inch265")
        let noStorage = device("iPhone 18")
        let folders = [
            folder(withFolder, ""), folder(withFolder, "13inch_m5"), folder(withFolder, "", app: true),
            folder(empty, ""),
        ]
        // Listed last on purpose: sorting must still put it first.
        let devices = [empty, noStorage, withFolder]

        let files = SimulatorFoldersModel.sections(devices: devices, folders: folders, query: "", scope: .files)
        // Simulators with a folder first, those still needing one at the bottom.
        #expect(files.first?.device.name == "13inch260")
        #expect(Set(files.dropFirst().map(\.device.name)) == ["13inch265", "iPhone 18"])
        #expect(files.map(\.needsFolder) == [false, true, true])
        let byName = Dictionary(uniqueKeysWithValues: files.map { ($0.device.name, $0) })
        #expect(byName["13inch260"]?.folders.map(\.relativePath) == ["13inch_m5"])
        #expect(byName["13inch260"]?.localStorage?.isRoot == true)
        #expect(byName["13inch265"]?.folders.map(\.relativePath) == [""])
        #expect(byName["iPhone 18"]?.folders.isEmpty == true)
        #expect(byName["iPhone 18"]?.localStorage == nil)

        // The app's Documents root always stays.
        let apps = SimulatorFoldersModel.sections(devices: devices, folders: folders, query: "", scope: .apps)
        #expect(apps.map(\.device.name) == ["13inch260"])
        #expect(apps.first?.folders.map(\.relativePath) == [""])

        // Search hides simulators that do not match, including those without storage.
        let search = SimulatorFoldersModel.sections(devices: devices, folders: folders, query: "m5", scope: .files)
        #expect(search.map(\.device.name) == ["13inch260"])
    }

    @Test func createsFolderWithValidName() throws {
        let home = try TempHome()
        let parent = try home.make("Storage/")
        let created = try SimulatorFileCopier.createFolder(named: "  13inch265 ", in: parent)
        #expect(created.lastPathComponent == "13inch265")
        #expect(created.isDirectory)

        #expect(throws: CopyError.alreadyExists("13inch265")) { try SimulatorFileCopier.createFolder(named: "13inch265", in: parent) }
        #expect(throws: CopyError.emptyName) { try SimulatorFileCopier.createFolder(named: "  ", in: parent) }
        #expect(throws: CopyError.invalidName) { try SimulatorFileCopier.createFolder(named: ".hidden", in: parent) }
        #expect(throws: CopyError.invalidName) { try SimulatorFileCopier.createFolder(named: "a/b", in: parent) }
    }

    // MARK: - Copier

    private let deleting = SimulatorFileCopier { try FileManager.default.removeItem(at: $0) }

    @Test func uniqueDestinationLikeFinder() {
        let folder = URL(fileURLWithPath: "/f")
        let taken: Set<String> = ["/f/a.pfx", "/f/a 2.pfx", "/f/dir"]
        #expect(SimulatorFileCopier.uniqueDestination(for: "a.pfx", in: folder) { taken.contains($0) }.path == "/f/a 3.pfx")
        #expect(SimulatorFileCopier.uniqueDestination(for: "dir", in: folder) { taken.contains($0) }.path == "/f/dir 2")
        #expect(SimulatorFileCopier.uniqueDestination(for: "b.pfx", in: folder) { taken.contains($0) }.path == "/f/b.pfx")
    }

    @Test func copiesFilesAndFolders() async throws {
        let home = try TempHome()
        let file = try home.make("Downloads/cert.pfx", bytes: 10)
        try home.make("Downloads/Bundle/a.txt")
        let target = try home.make("Target/")

        try await deleting.copy(file, into: target, policy: .keepBoth)
        try await deleting.copy(home.url.appendingPathComponent("Downloads/Bundle"), into: target, policy: .keepBoth)

        #expect(FileManager.default.fileExists(atPath: target.appendingPathComponent("cert.pfx").path))
        #expect(FileManager.default.fileExists(atPath: target.appendingPathComponent("Bundle/a.txt").path))
        #expect(FileManager.default.fileExists(atPath: file.path)) // source untouched
    }

    @Test func conflictsKeepBothOrReplace() async throws {
        let home = try TempHome()
        let source = try home.make("Downloads/cert.pfx", bytes: 10)
        let target = try home.make("Target/")
        try home.make("Target/cert.pfx", bytes: 3)

        #expect(SimulatorFileCopier.conflicts([source], in: target) == [source])

        let kept = try await deleting.copy(source, into: target, policy: .keepBoth)
        #expect(kept.lastPathComponent == "cert 2.pfx")

        try await deleting.copy(source, into: target, policy: .replace)
        let size = try FileManager.default.attributesOfItem(atPath: target.appendingPathComponent("cert.pfx").path)[.size] as? Int
        #expect(size == 10)
    }

    @Test func refusesSameLocationAndCopyIntoItself() async throws {
        let home = try TempHome()
        let file = try home.make("Target/cert.pfx")
        let folder = try home.make("Folder/Inner/")
        let target = home.url.appendingPathComponent("Target")

        #expect(SimulatorFileCopier.conflicts([file], in: target).isEmpty)
        await #expect(throws: CopyError.self) {
            try await deleting.copy(file, into: target, policy: .replace)
        }
        #expect(FileManager.default.fileExists(atPath: file.path))
        await #expect(throws: CopyError.self) {
            try await deleting.copy(folder.deletingLastPathComponent(), into: folder, policy: .keepBoth)
        }
    }

    // MARK: - Simulators deleted elsewhere

    @MainActor
    private func model(_ home: TempHome) -> SimulatorFoldersModel {
        SimulatorFoldersModel(developerRoot: home.url.appendingPathComponent("Library/Developer"),
                              copier: SimulatorFileCopier { _ in })
    }

    @MainActor @Test func deletedSimulatorDisappearsWhenTheScreenAppears() async throws {
        let home = try TempHome()
        let kept = try makeDevice(in: home, name: "iPad Kept")
        let gone = try makeDevice(in: home, name: "iPad Gone")
        _ = try makeLocalStorage(kept, folders: ["A"])
        _ = try makeLocalStorage(gone, folders: ["B"])
        let model = model(home)
        await model.scan()
        #expect(model.devices.count == 2)

        try FileManager.default.removeItem(at: gone)
        model.removeDeletedDevices()
        #expect(model.devices.map(\.name) == ["iPad Kept"])
        #expect(model.folders.allSatisfy { $0.device.name == "iPad Kept" })
        #expect(model.report == nil)
    }

    @MainActor @Test func dropOnDeletedSimulatorSaysSoAndCopiesNothing() async throws {
        let home = try TempHome()
        let device = try makeDevice(in: home, name: "iPad Gone")
        _ = try makeLocalStorage(device, folders: ["Inbox"])
        let source = try home.make("Desktop/photo.png")
        let model = model(home)
        await model.scan()
        let inbox = try #require(model.folders.first { $0.relativePath == "Inbox" })

        try FileManager.default.removeItem(at: device)
        model.drop([source], on: inbox)
        #expect(model.report?.failures.first?.title == "Simulator đã bị xóa")
        #expect(model.devices.isEmpty)
        #expect(model.folders.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: device.path))
    }

    @MainActor @Test func creatingInARemovedFolderUpdatesTheList() async throws {
        let home = try TempHome()
        let device = try makeDevice(in: home, name: "iPad")
        let storage = try makeLocalStorage(device, folders: ["Old"])
        let model = model(home)
        await model.scan()
        let old = try #require(model.folders.first { $0.relativePath == "Old" })

        try FileManager.default.removeItem(at: storage.appendingPathComponent("Old"))
        model.startCreate(in: old)
        #expect(model.pendingCreate == nil)
        #expect(model.report?.failures.first?.title == "Thư mục không còn")
        // The simulator stays, without the removed folder.
        #expect(model.devices.count == 1)
        #expect(!model.folders.contains { $0.relativePath == "Old" })
    }

    @MainActor @Test func createInDeletedSimulatorDoesNotLeaveAnEmptyCard() async throws {
        let home = try TempHome()
        let device = try makeDevice(in: home, name: "iPad Gone")
        _ = try makeLocalStorage(device, folders: [])
        let model = model(home)
        await model.scan()
        let root = try #require(model.folders.first { $0.isRoot && $0.isInFilesApp })
        model.startCreate(in: root)
        let pending = try #require(model.pendingCreate)

        try FileManager.default.removeItem(at: device)
        model.newFolderName = "New"
        model.create(pending)
        #expect(model.report?.failures.first?.title == "Simulator đã bị xóa")
        // Not shown as a simulator that never opened the Files app.
        #expect(model.sections(query: "", scope: .files).isEmpty)
    }
}
