import Foundation

/// Sample apps and leftovers for `--demo` (see `DemoMode`). Every name is made up.
extension UninstallerModel {
    private struct DemoApp {
        let name: String
        let bundleID: String
        let version: String
        let appGB: Double
        let dataGB: Double
        let lastUsed: Date?
        var appStore = false
        var running = false
    }

    private static let demoCatalog: [DemoApp] = [
        DemoApp(name: "PixelForge", bundleID: "io.pixelforge.app", version: "5.2.1", appGB: 18.6, dataGB: 2.9,
                lastUsed: DemoMode.ago(days: 120)),
        DemoApp(name: "CodeNest", bundleID: "dev.codenest.editor", version: "1.96", appGB: 0.62, dataGB: 7.4,
                lastUsed: DemoMode.ago(minutes: 2), running: true),
        DemoApp(name: "Waveform Studio", bundleID: "com.waveform.studio", version: "11.4", appGB: 3.1, dataGB: 3.4,
                lastUsed: DemoMode.ago(days: 9), appStore: true),
        DemoApp(name: "Harbor", bundleID: "app.harbor.desktop", version: "4.38", appGB: 2.2, dataGB: 2.6,
                lastUsed: DemoMode.ago(hours: 1), running: true),
        DemoApp(name: "Sketchpad Pro", bundleID: "com.sketchpad.pro", version: "126.1", appGB: 0.54, dataGB: 1.1,
                lastUsed: DemoMode.ago(days: 200)),
        DemoApp(name: "Northwind Mail", bundleID: "com.northwind.mail", version: "3.8", appGB: 0.41, dataGB: 1.2,
                lastUsed: DemoMode.ago(minutes: 15), running: true),
        DemoApp(name: "Ledger", bundleID: "com.ledger.finance", version: "2.4", appGB: 0.38, dataGB: 0.71,
                lastUsed: DemoMode.ago(days: 4), appStore: true),
        DemoApp(name: "Atlas Maps", bundleID: "com.atlas.maps", version: "7.0", appGB: 0.52, dataGB: 0.43,
                lastUsed: DemoMode.ago(days: 31), appStore: true),
        DemoApp(name: "Notely", bundleID: "com.notely.mac", version: "4.1", appGB: 0.31, dataGB: 0.33,
                lastUsed: DemoMode.ago(minutes: 40), appStore: true, running: true),
        DemoApp(name: "Tempo", bundleID: "fm.tempo.player", version: "1.2.48", appGB: 0.29, dataGB: 0.12,
                lastUsed: DemoMode.ago(days: 2)),
        DemoApp(name: "Glimpse", bundleID: "app.glimpse.capture", version: "2.9", appGB: 0.11, dataGB: 0.09,
                lastUsed: DemoMode.ago(days: 150), appStore: true),
        DemoApp(name: "Pocket Translate", bundleID: "com.pockettranslate.mac", version: "3.3", appGB: 0.08, dataGB: 0.04,
                lastUsed: nil),
    ]

    static var demoRunningBundleIDs: Set<String> {
        Set(demoCatalog.filter(\.running).map(\.bundleID))
    }

    static func demoApps() -> [InstalledApp] {
        demoCatalog.map { sample in
            let gb = DemoMode.gigabytes
            let files = [
                RelatedFile(url: DemoMode.home("Library/Application Support/\(sample.name)"), kind: .appSupport,
                            sizeBytes: gb(sample.dataGB * 0.7)),
                RelatedFile(url: DemoMode.home("Library/Caches/\(sample.bundleID)"), kind: .caches,
                            sizeBytes: gb(sample.dataGB * 0.25)),
                RelatedFile(url: DemoMode.home("Library/Logs/\(sample.name)"), kind: .logs,
                            sizeBytes: gb(sample.dataGB * 0.04)),
                RelatedFile(url: DemoMode.home("Library/Preferences/\(sample.bundleID).plist"), kind: .preferences,
                            sizeBytes: 12_000),
                RelatedFile(url: DemoMode.home("Library/HTTPStorages/\(sample.bundleID)"), kind: .webData,
                            sizeBytes: gb(sample.dataGB * 0.01)),
            ]
            return InstalledApp(
                url: URL(fileURLWithPath: "/Applications/\(sample.name).app"), name: sample.name, bundleID: sample.bundleID,
                version: sample.version, lastUsed: sample.lastUsed, isAppStore: sample.appStore,
                bundleSize: gb(sample.appGB), files: files
            )
        }
    }

    static func demoLeftovers() -> [LeftoverGroup] {
        let samples: [(String, Double, String?)] = [
            ("com.oldvendor.PhotoLab", 1.86, nil),
            ("net.streamly.desktop", 0.64, nil),
            ("io.pixelforge.helper", 0.21, "PixelForge"),
            ("com.quicknote.mac", 0.048, nil),
        ]
        return samples.map { bundleID, gigabytes, vendorApp in
            let files = [
                RelatedFile(url: DemoMode.home("Library/Application Support/\(bundleID)"), kind: .appSupport,
                            sizeBytes: DemoMode.gigabytes(gigabytes * 0.8)),
                RelatedFile(url: DemoMode.home("Library/Caches/\(bundleID)"), kind: .caches,
                            sizeBytes: DemoMode.gigabytes(gigabytes * 0.2)),
                RelatedFile(url: DemoMode.home("Library/Preferences/\(bundleID).plist"), kind: .preferences, sizeBytes: 8_000),
            ]
            return LeftoverGroup(id: bundleID.lowercased(), displayName: bundleID, files: files, sameVendorApp: vendorApp)
        }
    }
}
