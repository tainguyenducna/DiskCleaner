import Foundation

/// Sample items for `--demo` (see `DemoMode`). Every name is made up.
extension SystemCleanupModel {
    static let demoFreeSpace = DemoMode.gigabytes(182.4)

    static func demoItems() -> [CleanItem] {
        typealias D = DemoMode
        let safe: [(String, String, String, Double)] = [
            ("Library/Caches/io.pixelforge.app", "PixelForge", "Cache", 3.42),
            ("Library/Caches/dev.codenest.editor.ShipIt", "dev.codenest.editor.ShipIt", "Cache", 1.58),
            ("Library/Caches/org.swift.swiftpm", "org.swift.swiftpm", "Cache", 0.61),
            ("Library/Caches/app.harbor.desktop", "Harbor", "Cache", 0.48),
            ("Library/Logs/CoreSimulator", "Log CoreSimulator", "Simulator", 0.12),
            ("Library/Developer/Xcode/iOS DeviceSupport/iPhone17,1 18.6 (22G86)", "iOS DeviceSupport 18.6", "Xcode", 4.9),
            (".npm/_cacache", "Cache npm", "Package", 0.84),
            (".gradle/caches", "Cache Gradle", "Package", 1.27),
        ]
        var items = safe.map { path, title, category, size in
            CleanItem.path(D.home(path), title: title, category: category, group: .safe, sizeBytes: D.gigabytes(size))
        }

        items.append(CleanItem.path(D.home("Library/Application Support/Waveform Studio"), title: "Waveform Studio",
                                    category: "App data", group: .review, sizeBytes: D.gigabytes(6.8)))
        items.append(CleanItem.path(D.home("Library/Developer/Xcode/Archives"), title: "Xcode Archives",
                                    category: "Xcode", group: .review, sizeBytes: D.gigabytes(3.1)))
        items.append(CleanItem(
            id: "runtime:demo-ios-18", title: "Runtime iOS 18.6",
            detail: L("Build 22G84 · dùng lần cuối 2 tháng trước", "Build 22G84 · last used 2 months ago"),
            category: "Runtime", group: .review, sizeBytes: D.gigabytes(8.7),
            action: .deleteRuntime(identifier: "demo-ios-18"),
            note: L("1 simulator đang dùng runtime này sẽ không chạy được nữa", "1 simulator using this runtime will stop working")
        ))
        items.append(CleanItem(
            id: "sim:0D8A3C1E-DEMO-4F21-9B6A-1C2D3E4F5A6B", title: "iPhone 16e",
            detail: "iOS 18.6 · 0D8A3C1E-DEMO-4F21-9B6A-1C2D3E4F5A6B",
            category: "Simulator", group: .review, sizeBytes: D.gigabytes(2.4),
            action: .deleteSimulator(udid: "0D8A3C1E-DEMO-4F21-9B6A-1C2D3E4F5A6B")
        ))
        return items.sorted { $0.sizeBytes > $1.sizeBytes }
    }
}
