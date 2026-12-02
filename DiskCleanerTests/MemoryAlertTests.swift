import Foundation
import Testing
@testable import DiskCleaner

@Suite("Memory alerts")
struct MemoryAlertTests {
    private let start = Date(timeIntervalSinceReferenceDate: 0)

    private func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }

    /// `#expect` cannot call a mutating method, so the policy lives in a reference type.
    private final class Policy {
        var value: PressureAlertPolicy
        init(_ value: PressureAlertPolicy = PressureAlertPolicy()) { self.value = value }
        func shouldAlert(for pressure: MemoryPressure, at date: Date) -> Bool {
            value.shouldAlert(for: pressure, at: date)
        }
    }

    @Test func shortSpikeDoesNotAlert() {
        let policy = Policy()
        #expect(!policy.shouldAlert(for: .warning, at: at(0)))
        #expect(!policy.shouldAlert(for: .warning, at: at(2)))
        #expect(!policy.shouldAlert(for: .normal, at: at(4)))
        #expect(!policy.shouldAlert(for: .warning, at: at(6)))
    }

    @Test func sustainedPressureAlertsOnce() {
        let policy = Policy()
        let results = (0..<10).map { policy.shouldAlert(for: .warning, at: at(Double($0) * 2)) }
        #expect(results == [false, false, true, false, false, false, false, false, false, false])
    }

    @Test func escalationAlertsDuringCooldown() {
        let policy = Policy()
        for second in [0.0, 2, 4] { _ = policy.shouldAlert(for: .warning, at: at(second)) }
        #expect(policy.shouldAlert(for: .critical, at: at(6)))
        #expect(!policy.shouldAlert(for: .critical, at: at(8)))
        // Dropping back to warning is not news.
        #expect(!policy.shouldAlert(for: .warning, at: at(10)))
    }

    @Test func alertsAgainAfterCooldown() {
        let policy = Policy(PressureAlertPolicy(requiredSamples: 1, cooldown: 60))
        #expect(policy.shouldAlert(for: .warning, at: at(0)))
        #expect(!policy.shouldAlert(for: .warning, at: at(59)))
        #expect(policy.shouldAlert(for: .warning, at: at(60)))
    }

    @Test func recoveryDoesNotResetCooldown() {
        let policy = Policy(PressureAlertPolicy(requiredSamples: 1, cooldown: 60))
        #expect(policy.shouldAlert(for: .warning, at: at(0)))
        #expect(!policy.shouldAlert(for: .normal, at: at(10)))
        // Flapping between normal and warning must not spam.
        #expect(!policy.shouldAlert(for: .warning, at: at(20)))
    }

    @MainActor
    @Test func alertBodyListsTopApps() {
        let gb: UInt64 = 1 << 30
        let snapshot = MemorySnapshot(date: start, total: 24 * gb, appMemory: 8 * gb, wired: 4 * gb, compressed: 8 * gb,
                                      cachedFiles: 3 * gb, swapUsed: 3 * gb, pressure: .warning)
        let top = [
            MemoryConsumer(id: "/Applications/Chrome.app", name: "Chrome", bundleURL: URL(fileURLWithPath: "/Applications/Chrome.app"),
                           pids: [1], footprint: 5 * gb, isProtected: false),
        ]
        let body = MemoryModel.alertBody(snapshot, top: top)
        #expect(body.contains("20 GB / 24 GB"))
        #expect(body.contains("swap 3 GB"))
        #expect(body.contains("Chrome 5 GB"))
    }
}
