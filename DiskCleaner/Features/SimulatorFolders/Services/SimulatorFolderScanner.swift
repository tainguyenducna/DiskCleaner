import Foundation

/// Finds simulators anywhere under `~/Library/Developer` and lists the folders files can be copied
/// into: the Files app's "On My iPad" storage and each app's `Documents`.
///
/// Simulators are not only in `CoreSimulator/Devices`: Xcode keeps separate device sets for
/// parallel tests (`XCTestDevices`), SwiftUI previews and playgrounds. Any folder holding a
/// `device.plist` counts, so new locations are picked up without code changes.
struct SimulatorFolderScanner: Sendable {
    let developerRoot: URL
    /// How deep below `developerRoot` a simulator folder may be
    /// (`Xcode/UserData/Previews/Simulator Devices/<UDID>` is 5).
    var maxDeviceDepth = 5
    /// How deep subfolders are listed below "On My iPad" or `Documents`.
    var maxFolderDepth = 3

    static let localStorageGroup = "group.com.apple.FileProvider.LocalStorage"
    private static let metadataFile = ".com.apple.mobile_container_manager.metadata.plist"

    /// Large folders under `~/Library/Developer` that never contain simulators. `CoreDevice` is a
    /// virtual file system that mirrors devices and is slow to walk.
    private static let skipped = [
        "CoreDevice", "DVTDownloads",
        "CoreSimulator/Caches", "CoreSimulator/Volumes", "CoreSimulator/Images",
        "CoreSimulator/Profiles", "CoreSimulator/Cryptex", "CoreSimulator/Temp",
        "Xcode/DerivedData", "Xcode/Archives", "Xcode/Products", "Xcode/DocumentationCache",
        "Xcode/iOS DeviceSupport", "Xcode/watchOS DeviceSupport", "Xcode/tvOS DeviceSupport",
        "Xcode/visionOS DeviceSupport", "Xcode/macOS DeviceSupport", "Xcode/iOS Device Logs",
    ]

    private static let setNames = [
        "CoreSimulator/Devices": nil,
        "XCTestDevices": "Test",
        "Xcode/UserData/Previews/Simulator Devices": "Preview",
        "XCPGDevices": "Playground",
    ] as [String: String?]

    static func defaultRoot(home: String = NSHomeDirectory()) -> URL {
        URL(fileURLWithPath: home).appendingPathComponent("Library/Developer", isDirectory: true)
    }

    struct Result: Sendable {
        /// Every simulator found, including those without any folder (Files app never opened).
        var devices: [SimulatorDevice] = []
        var folders: [SimulatorFolder] = []
    }

    func scan() -> Result {
        let devices = findDevices()
        return Result(devices: devices, folders: devices.flatMap(folders(of:)))
    }

    // MARK: - Devices

    func findDevices() -> [SimulatorDevice] {
        let skipped = Set(Self.skipped)
        var devices: [SimulatorDevice] = []

        /// `relative` is the path below `developerRoot`, compared with `skipped`.
        func walk(_ folder: URL, relative: String, depth: Int) {
            if FileManager.default.fileExists(atPath: folder.appendingPathComponent("device.plist").path) {
                if let device = device(at: folder) { devices.append(device) }
                return
            }
            guard depth < maxDeviceDepth else { return }
            for child in Self.subfolders(of: folder) {
                let childRelative = relative.isEmpty ? child.lastPathComponent : relative + "/" + child.lastPathComponent
                guard !skipped.contains(childRelative) else { continue }
                walk(child, relative: childRelative, depth: depth + 1)
            }
        }
        walk(developerRoot, relative: "", depth: 0)
        return devices
    }

    /// Reads `device.plist`. `nil` for a device that simctl marked as deleted.
    func device(at folder: URL) -> SimulatorDevice? {
        guard let plist = Self.readPlist(folder.appendingPathComponent("device.plist")),
              plist["isDeleted"] as? Bool != true
        else { return nil }

        let runtimeID = plist["runtime"] as? String ?? ""
        return SimulatorDevice(
            url: folder,
            udid: plist["UDID"] as? String ?? folder.lastPathComponent,
            name: plist["name"] as? String ?? folder.lastPathComponent,
            runtime: Self.runtimeName(runtimeID),
            deviceType: plist["deviceType"] as? String ?? "",
            isBooted: plist["state"] as? Int == 3,
            lastUsed: plist["lastUsedAt"] as? Date,
            setName: setName(for: folder.deletingLastPathComponent())
        )
    }

    /// `com.apple.CoreSimulator.SimRuntime.iOS-26-0` → `iOS 26.0`
    static func runtimeName(_ identifier: String) -> String {
        guard let last = identifier.split(separator: ".").last else { return identifier }
        let parts = last.split(separator: "-")
        guard let platform = parts.first, parts.count > 1 else { return String(last) }
        return "\(platform) \(parts.dropFirst().joined(separator: "."))"
    }

    private func setName(for setFolder: URL) -> String? {
        let root = developerRoot.resolvingSymlinksInPath().path + "/"
        let path = setFolder.resolvingSymlinksInPath().path
        let relative = path.hasPrefix(root) ? String(path.dropFirst(root.count)) : path
        if let known = Self.setNames[relative] { return known }
        return relative
    }

    // MARK: - Folders

    func folders(of device: SimulatorDevice) -> [SimulatorFolder] {
        let containers = device.url.appendingPathComponent("data/Containers")
        var result: [SimulatorFolder] = []

        for group in Self.subfolders(of: containers.appendingPathComponent("Shared/AppGroup"))
        where Self.containerIdentifier(group) == Self.localStorageGroup {
            let storage = group.appendingPathComponent("File Provider Storage")
            if storage.isDirectory {
                result += collect(root: storage, location: .files, device: device)
            }
        }

        let appNames = appNames(in: containers.appendingPathComponent("Bundle/Application"))
        var apps: [SimulatorFolder] = []
        for container in Self.subfolders(of: containers.appendingPathComponent("Data/Application")) {
            guard let bundleID = Self.containerIdentifier(container), !bundleID.hasPrefix("com.apple.") else { continue }
            let documents = container.appendingPathComponent("Documents")
            guard documents.isDirectory else { continue }
            let location = SimulatorFolder.Location.app(bundleID: bundleID, name: appNames[bundleID] ?? bundleID)
            apps += collect(root: documents, location: location, device: device)
        }
        return result + apps
    }

    /// The root itself plus its subfolders down to `maxFolderDepth`, sorted by path.
    func collect(root: URL, location: SimulatorFolder.Location, device: SimulatorDevice) -> [SimulatorFolder] {
        var result = [SimulatorFolder(url: root, device: device, location: location, relativePath: "",
                                      itemCount: Self.itemCount(of: root))]
        func walk(_ folder: URL, prefix: String, depth: Int) {
            guard depth < maxFolderDepth else { return }
            for child in Self.subfolders(of: folder) {
                let relative = prefix + child.lastPathComponent
                result.append(SimulatorFolder(url: child, device: device, location: location, relativePath: relative,
                                              itemCount: Self.itemCount(of: child)))
                walk(child, prefix: relative + "/", depth: depth + 1)
            }
        }
        walk(root, prefix: "", depth: 0)
        return result.sorted { $0.relativePath.localizedStandardCompare($1.relativePath) == .orderedAscending }
    }

    /// Bundle ID → display name of the apps installed on the simulator.
    private func appNames(in bundles: URL) -> [String: String] {
        var names: [String: String] = [:]
        for container in Self.subfolders(of: bundles) {
            guard let bundleID = Self.containerIdentifier(container),
                  let app = (try? FileManager.default.contentsOfDirectory(at: container, includingPropertiesForKeys: nil))?
                      .first(where: { $0.pathExtension == "app" }),
                  let info = Self.readPlist(app.appendingPathComponent("Info.plist"))
            else { continue }
            names[bundleID] = info["CFBundleDisplayName"] as? String
                ?? info["CFBundleName"] as? String
                ?? app.deletingPathExtension().lastPathComponent
        }
        return names
    }

    // MARK: - Helpers

    /// Visible, real (non-symlink) folders that are not packages (`.app`, `.realm.management`…).
    static func subfolders(of folder: URL) -> [URL] {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey, .isPackageKey]
        let children = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]
        )) ?? []
        return children.filter { child in
            guard let values = try? child.resourceValues(forKeys: Set(keys)) else { return false }
            return values.isDirectory == true && values.isSymbolicLink != true && values.isPackage != true
        }
    }

    static func itemCount(of folder: URL) -> Int {
        (try? FileManager.default.contentsOfDirectory(atPath: folder.path))?.filter { !$0.hasPrefix(".") }.count ?? 0
    }

    /// Bundle ID or app group of a simulator data container.
    static func containerIdentifier(_ container: URL) -> String? {
        readPlist(container.appendingPathComponent(metadataFile))?["MCMMetadataIdentifier"] as? String
    }

    private static func readPlist(_ url: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
    }
}
