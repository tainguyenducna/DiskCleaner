import Foundation
import Testing
@testable import DiskCleaner

@Suite("List tools")
struct ListToolsTests {
    private func app(size: Int64, lastUsed: Date? = nil, appStore: Bool = false) -> InstalledApp {
        InstalledApp(url: URL(fileURLWithPath: "/Applications/A.app"), name: "A", bundleID: "net.example.a",
                     version: nil, lastUsed: lastUsed, isAppStore: appStore, bundleSize: size)
    }

    @Test func runningFilterUsesRunningState() {
        let a = app(size: 10)
        #expect(AppFilter.running.matches(a, isRunning: true))
        #expect(!AppFilter.running.matches(a, isRunning: false))
        #expect(AppFilter.all.matches(a, isRunning: false))
    }

    @Test func largeFilterCountsAppAndDataFromOneGB() {
        #expect(AppFilter.large.matches(app(size: AppFilter.largeBytes), isRunning: false))
        #expect(!AppFilter.large.matches(app(size: AppFilter.largeBytes - 1), isRunning: false))

        var withData = app(size: 600_000_000)
        withData.files = [RelatedFile(url: URL(fileURLWithPath: "/Users/t/Library/Caches/a"), kind: .caches, sizeBytes: 500_000_000)]
        #expect(AppFilter.large.matches(withData, isRunning: false))
    }

    @Test func otherFiltersKeepTheirMeaning() {
        let old = Date().addingTimeInterval(-100 * 86_400)
        #expect(AppFilter.rarelyUsed.matches(app(size: 1, lastUsed: old), isRunning: false))
        #expect(!AppFilter.rarelyUsed.matches(app(size: 1, lastUsed: nil), isRunning: false))
        #expect(AppFilter.appStore.matches(app(size: 1, appStore: true), isRunning: false))
    }

    @Test func scanTimeShowsDayOnlyWhenNotToday() {
        #expect(Date().scanTimeText.hasPrefix("Quét lúc "))
        #expect(!Date().scanTimeText.contains("/"))
        let yesterday = Date().addingTimeInterval(-86_400)
        #expect(yesterday.scanTimeText.contains("/"))
    }
}
