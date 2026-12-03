import Foundation

/// Sample simulators and folders for `--demo` (see `DemoMode`). Every folder and app name is made up.
extension SimulatorFoldersModel {
    private struct DemoDevice {
        let name: String
        let runtime: String
        let type: String
        let udid: String
        let lastUsed: Date
        var booted = false
        /// Subfolders of "On My iPad/iPhone" with their item counts; `nil` when the Files app
        /// was never opened.
        var folders: [(String, Int)]?
        var appFolders: [(String, Int)] = []
    }

    private static let demoDevices: [DemoDevice] = [
        DemoDevice(name: "iPad Pro 13-inch (M5)", runtime: "iOS 26.1", type: "iPad-Pro-13-inch-M5",
                   udid: "4B7E2A90-DEMO-4C1D-8E3F-6A5B4C3D2E10", lastUsed: DemoMode.ago(minutes: 3), booted: true,
                   folders: [("Invoices", 12), ("Invoices/2026", 4), ("Sample PDFs", 7)],
                   appFolders: [("Exports", 3)]),
        DemoDevice(name: "iPhone 17 Pro", runtime: "iOS 26.1", type: "iPhone-17-Pro",
                   udid: "9C1F5E32-DEMO-47A8-B2C6-0D9E8F7A6B51", lastUsed: DemoMode.ago(hours: 2),
                   folders: [("Test Photos", 24)]),
        DemoDevice(name: "iPad Air 11-inch (M3)", runtime: "iOS 18.6", type: "iPad-Air-11-inch-M3",
                   udid: "2E8D4B61-DEMO-4A93-9F17-5C3B2A1D0E92", lastUsed: DemoMode.ago(hours: 20),
                   folders: [("Fixtures", 5), ("Fixtures/Large", 2)]),
        DemoDevice(name: "iPhone 16e", runtime: "iOS 18.6", type: "iPhone-16e",
                   udid: "7A3C9D05-DEMO-4E62-8B1F-2D4C6E8A0B73", lastUsed: DemoMode.ago(days: 1),
                   folders: [("Onboarding", 0)]),
        DemoDevice(name: "iPad mini (A17 Pro)", runtime: "iOS 26.1", type: "iPad-mini-A17-Pro",
                   udid: "5D2B8F47-DEMO-4B15-A3E9-7C1D0F2E4A86", lastUsed: DemoMode.ago(days: 6),
                   folders: [("Reading List", 9)]),
        DemoDevice(name: "iPhone 17 Pro Max", runtime: "iOS 26.1", type: "iPhone-17-Pro-Max",
                   udid: "1F6A0C28-DEMO-49D7-B4E2-8A3C5D7F9B04", lastUsed: DemoMode.ago(days: 14), folders: nil),
    ]

    static func demoData(developerRoot: URL) -> (devices: [SimulatorDevice], folders: [SimulatorFolder]) {
        var devices: [SimulatorDevice] = []
        var folders: [SimulatorFolder] = []
        for sample in demoDevices {
            let deviceURL = developerRoot.appendingPathComponent("CoreSimulator/Devices/\(sample.udid)")
            let device = SimulatorDevice(
                url: deviceURL, udid: sample.udid, name: sample.name, runtime: sample.runtime,
                deviceType: "com.apple.CoreSimulator.SimDeviceType.\(sample.type)",
                isBooted: sample.booted, lastUsed: sample.lastUsed, setName: nil
            )
            devices.append(device)

            if let samples = sample.folders {
                let storage = deviceURL.appendingPathComponent("data/Containers/Shared/AppGroup/DEMO/File Provider Storage")
                folders.append(SimulatorFolder(url: storage, device: device, location: .files, relativePath: "",
                                               itemCount: samples.count))
                for (path, count) in samples {
                    folders.append(SimulatorFolder(url: storage.appendingPathComponent(path), device: device,
                                                   location: .files, relativePath: path, itemCount: count))
                }
            }
            let documents = deviceURL.appendingPathComponent("data/Containers/Data/Application/DEMO/Documents")
            let app = SimulatorFolder.Location.app(bundleID: "com.example.Notely", name: "Notely")
            folders.append(SimulatorFolder(url: documents, device: device, location: app, relativePath: "",
                                           itemCount: sample.appFolders.count))
            for (path, count) in sample.appFolders {
                folders.append(SimulatorFolder(url: documents.appendingPathComponent(path), device: device,
                                               location: app, relativePath: path, itemCount: count))
            }
        }
        return (devices, folders)
    }
}
