import Foundation
import Testing
@testable import DiskCleaner

@MainActor
@Suite("Demo mode")
struct DemoModeTests {
    @Test func offWithoutLaunchArgument() {
        #expect(!DemoMode.isOn)
    }

    @Test func sampleAppsAreUniqueAndSomeRun() {
        let apps = UninstallerModel.demoApps()
        #expect(Set(apps.map(\.id)).count == apps.count)
        #expect(!UninstallerModel.demoRunningBundleIDs.isEmpty)
        #expect(UninstallerModel.demoRunningBundleIDs.isSubset(of: Set(apps.map(\.bundleID))))
    }

    @Test func samplePathsStayInHomeOrApplications() {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let paths = UninstallerModel.demoApps().flatMap { $0.allFiles.map(\.url.path) }
            + SystemCleanupModel.demoItems().compactMap { $0.fileURL?.path }
        #expect(paths.allSatisfy { $0.hasPrefix(home) || $0.hasPrefix("/Applications/") })
    }

    @Test func sampleSimulatorsCoverBothSections() {
        let root = URL(fileURLWithPath: "/tmp/Developer")
        let data = SimulatorFoldersModel.demoData(developerRoot: root)
        let sections = SimulatorFoldersModel.sections(devices: data.devices, folders: data.folders, query: "", scope: .files)
        #expect(sections.contains { $0.needsFolder })
        #expect(sections.contains { !$0.needsFolder })
        #expect(sections.first?.device.isBooted == true)
    }

    @Test func sampleMemoryHistoryFillsTheChart() {
        let history = MemoryModel.demoHistory()
        #expect(history.count == MemoryModel.historyLength)
        #expect(history.allSatisfy { $0.used < $0.total })
    }
}
