import Foundation

/// Sample memory figures and processes for `--demo` (see `DemoMode`). Every app name is made up.
extension MemoryModel {
    private static let gib: UInt64 = 1 << 30

    /// Three minutes of readings, oldest first, gently moving around 62 % of 32 GB.
    static func demoHistory(count: Int = historyLength) -> [MemorySnapshot] {
        (0..<count).map { index in
            let wave = sin(Double(index) / 9) * 0.6 + sin(Double(index) / 3.7) * 0.25
            let app = UInt64((10.2 + wave) * Double(gib))
            return MemorySnapshot(
                date: Date().addingTimeInterval(-Double(count - 1 - index) * 2),
                total: 32 * gib, appMemory: app, wired: UInt64(4.3 * Double(gib)),
                compressed: UInt64(5.4 * Double(gib)), cachedFiles: UInt64(7.1 * Double(gib)),
                swapUsed: UInt64(1.2 * Double(gib)), pressure: .normal
            )
        }
    }

    static func demoConsumers() -> [MemoryConsumer] {
        let samples: [(String, Int, Double)] = [
            ("CodeNest", 31, 6.4), ("Harbor", 12, 4.1), ("PixelForge", 6, 2.7), ("Northwind Mail", 9, 1.6),
            ("Waveform Studio", 4, 1.2), ("Notely", 5, 0.86), ("Sketchpad Pro", 7, 0.74), ("Ledger", 3, 0.41),
            ("Atlas Maps", 4, 0.33), ("Tempo", 3, 0.21),
        ]
        var pid: Int32 = 4100
        return samples.map { name, processes, gigabytes in
            let pids = (0..<processes).map { _ in pid += 7; return pid }
            return MemoryConsumer(id: "/Applications/\(name).app", name: name,
                                  bundleURL: URL(fileURLWithPath: "/Applications/\(name).app"), pids: pids,
                                  footprint: UInt64(gigabytes * Double(gib)), isProtected: false)
        }
    }
}
