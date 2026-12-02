import Foundation
import Testing
@testable import DiskCleaner

@Suite("ProcessMonitor")
struct ProcessMonitorTests {
    private func sample(_ pid: Int32, _ path: String, _ mb: UInt64, otherUser: Bool = false) -> ProcessSample {
        ProcessSample(pid: pid, name: (path as NSString).lastPathComponent, path: path,
                      footprint: mb << 20, isOtherUser: otherUser)
    }

    private func group(_ samples: [ProcessSample], ownPID: Int32 = 999) -> [MemoryConsumer] {
        ProcessMonitor.group(samples, ownPID: ownPID) { ($0.lastPathComponent as NSString).deletingPathExtension }
    }

    @Test func appBundlePathIsOutermostApp() {
        let helper = "/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/Helpers/Google Chrome Helper (Renderer).app/Contents/MacOS/Google Chrome Helper (Renderer)"
        #expect(ProcessMonitor.appBundlePath(forExecutable: helper) == "/Applications/Google Chrome.app")
        #expect(ProcessMonitor.appBundlePath(forExecutable: "/opt/homebrew/bin/node") == nil)
    }

    @Test func helpersAreSummedIntoTheirApp() {
        let consumers = group([
            sample(1, "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", 500),
            sample(2, "/Applications/Google Chrome.app/Contents/Frameworks/X.framework/Helpers/Helper.app/Contents/MacOS/Helper", 300),
            sample(3, "/opt/homebrew/bin/node", 1_000),
        ])
        #expect(consumers.map(\.name) == ["node", "Google Chrome"])
        let chrome = consumers.first { $0.isApp }
        #expect(chrome?.pids == [1, 2])
        #expect(chrome?.footprint == 800 << 20)
        #expect(chrome?.isProtected == false)
    }

    @Test func systemPartsAreProtected() {
        let consumers = group([
            sample(1, "/System/Library/CoreServices/Finder.app/Contents/MacOS/Finder", 100),
            sample(2, "/System/Library/CoreServices/loginwindow.app/Contents/MacOS/loginwindow", 100),
            sample(3, "/usr/libexec/trustd", 100),
            sample(4, "", 100),
            sample(5, "/Applications/Foo.app/Contents/MacOS/Foo", 100, otherUser: true),
            sample(6, "/usr/local/bin/redis-server", 100),
            sample(7, "/System/Applications/Mail.app/Contents/MacOS/Mail", 100),
            sample(999, "/Users/me/bin/self", 100),
        ])
        func isProtected(_ name: String) -> Bool? { consumers.first { $0.name == name }?.isProtected }
        #expect(isProtected("Finder") == true)
        #expect(isProtected("loginwindow") == true)
        #expect(isProtected("trustd") == true)
        #expect(isProtected("") == true)
        #expect(isProtected("Foo") == true)
        #expect(isProtected("self") == true)
        #expect(isProtected("redis-server") == false)
        #expect(isProtected("Mail") == false)
    }

    @Test func liveSampleFindsThisProcess() {
        let samples = ProcessMonitor.sample()
        let me = samples.first { $0.pid == ProcessInfo.processInfo.processIdentifier }
        #expect(me != nil)
        #expect((me?.footprint ?? 0) > 0)
    }

    @Test func liveSnapshotIsConsistent() throws {
        let snapshot = try #require(MemoryStats.snapshot())
        #expect(snapshot.total == ProcessInfo.processInfo.physicalMemory)
        #expect(snapshot.used > 0)
        #expect(snapshot.used + snapshot.cachedFiles + snapshot.free >= snapshot.total || snapshot.free == 0)
    }

    @Test func protectedConsumerCannotBeQuit() {
        let consumer = MemoryConsumer(id: "pid:1", name: "launchd", bundleURL: nil, pids: [1], footprint: 0, isProtected: true)
        #expect(throws: RemovalError.self) { try MemoryActions.quit(consumer, force: true) }
    }
}
