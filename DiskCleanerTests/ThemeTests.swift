import Foundation
import Testing
@testable import DiskCleaner

@Suite("Theme")
struct ThemeTests {
    @Test func defaultsToLight() {
        #expect(ThemeMode.defaultMode == .light)
        #expect(ThemeMode.stored(nil) == .light)
    }

    @Test func unknownStoredValueFallsBackToLight() {
        #expect(ThemeMode.stored("purple") == .light)
        #expect(ThemeMode.stored("") == .light)
    }

    @Test func readsStoredMode() {
        for mode in ThemeMode.allCases {
            #expect(ThemeMode.stored(mode.rawValue) == mode)
        }
    }

    @Test func systemModeFollowsMacOS() {
        #expect(ThemeMode.system.appearance == nil)
        #expect(ThemeMode.light.appearance?.name == .aqua)
        #expect(ThemeMode.dark.appearance?.name == .darkAqua)
    }

    @Test func stableColorIsDeterministic() {
        #expect(GradientPair.stable(for: "ABC") == GradientPair.stable(for: "ABC"))
    }

    @MainActor
    @Test func simulatorsGetDistinctColorsKeptBetweenScans() {
        let devices = (0..<GradientPair.itemPalette.count).map { index in
            SimulatorDevice(url: URL(fileURLWithPath: "/sim/\(index)"), udid: "UDID-\(index)", name: "Sim \(index)",
                            runtime: "iOS 26.0", deviceType: "iPad", isBooted: false, lastUsed: nil, setName: nil)
        }
        let colors = devices.map { SimulatorFoldersModel.colors(for: $0, among: devices) }
        #expect(Set(colors).count == devices.count)

        // Same colours whatever order the scan returns the simulators in.
        let reversed = devices.reversed().map { $0 }
        #expect(devices.map { SimulatorFoldersModel.colors(for: $0, among: reversed) } == colors)
    }

    @MainActor
    @Test func bootedSimulatorUsesRunningColor() {
        let booted = SimulatorDevice(url: URL(fileURLWithPath: "/sim/b"), udid: "B", name: "B", runtime: "iOS 26.0",
                                     deviceType: "iPad", isBooted: true, lastUsed: nil, setName: nil)
        #expect(SimulatorFoldersModel.colors(for: booted, among: [booted]) == .running)
    }
}
