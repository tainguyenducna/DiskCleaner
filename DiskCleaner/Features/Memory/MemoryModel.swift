import Foundation
import Observation

@MainActor
@Observable
final class MemoryModel {
    private(set) var snapshot: MemorySnapshot?
    /// Recent readings for the chart, oldest first.
    private(set) var history: [MemorySnapshot] = []
    private(set) var consumers: [MemoryConsumer] = []
    private(set) var isPurging = false
    var showProtected = false
    var report: OperationReport?

    /// Notify when memory pressure stays high. Stored in `UserDefaults`.
    var alertsEnabled: Bool {
        didSet {
            guard alertsEnabled != oldValue else { return }
            UserDefaults.standard.set(alertsEnabled, forKey: Self.alertsEnabledKey)
            if alertsEnabled { Task { await refreshNotificationPermission(asking: true) } }
        }
    }
    /// `false` when the user turned DiskCleaner's notifications off in System Settings.
    private(set) var notificationsAllowed = true

    static let alertsEnabledKey = "memory.alertsEnabled"
    private var alertPolicy = PressureAlertPolicy()
    private var isMonitoringStats = false
    /// Feature ID put in notifications so a click opens this screen.
    private let featureID: String

    init(featureID: String) {
        self.featureID = featureID
        alertsEnabled = UserDefaults.standard.object(forKey: Self.alertsEnabledKey) as? Bool ?? true
    }

    static let statsInterval: Duration = .seconds(2)
    static let processInterval: Duration = .seconds(3)
    /// A constant, so it can be read off the main actor (default argument of `demoHistory`).
    nonisolated static let historyLength = 90

    var visibleConsumers: [MemoryConsumer] {
        Array(consumers.filter { showProtected || !$0.isProtected }.prefix(40))
    }

    /// The apps a user can quit, largest first.
    func topConsumers(_ count: Int) -> [MemoryConsumer] {
        Array(consumers.filter { !$0.isProtected }.prefix(count))
    }

    // MARK: - Monitoring

    /// System-wide figures. Runs from launch when background monitoring is on, otherwise only
    /// while the memory screen is visible. A second caller returns at once instead of doubling
    /// the readings.
    func monitorStats() async {
        guard !isMonitoringStats else { return }
        if DemoMode.isOn {
            history = Self.demoHistory()
            snapshot = history.last
            return
        }
        isMonitoringStats = true
        defer { isMonitoringStats = false }

        // Readings from an earlier visit would leave a gap in the chart.
        if let last = history.last, Date().timeIntervalSince(last.date) > 10 {
            history.removeAll()
        }
        while !Task.isCancelled {
            refreshStats()
            try? await Task.sleep(for: Self.statsInterval)
        }
    }

    /// Notifications only make sense while the app keeps running in the background.
    var alertsAvailable: Bool { FeatureFlags.backgroundMonitoring }

    /// Per-process figures, only while the memory screen is visible.
    func monitorProcesses() async {
        if DemoMode.isOn {
            consumers = Self.demoConsumers()
            return
        }
        while !Task.isCancelled {
            await refreshProcesses()
            try? await Task.sleep(for: Self.processInterval)
        }
    }

    func refreshStats() {
        guard let snapshot = MemoryStats.snapshot() else { return }
        self.snapshot = snapshot
        history.append(snapshot)
        if history.count > Self.historyLength { history.removeFirst(history.count - Self.historyLength) }

        if alertPolicy.shouldAlert(for: snapshot.pressure, at: snapshot.date), alertsEnabled, alertsAvailable {
            Task { await postPressureAlert(snapshot) }
        }
    }

    func refreshProcesses() async {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        consumers = await Task.detached(priority: .utility) {
            ProcessMonitor.group(ProcessMonitor.sample(), ownPID: ownPID) { url in
                (FileManager.default.displayName(atPath: url.path) as NSString).deletingPathExtension
            }
        }.value
    }

    // MARK: - Alerts

    func refreshNotificationPermission(asking: Bool = false) async {
        if asking, await UserNotifier.permission() == .notAsked {
            await UserNotifier.requestPermission()
        }
        notificationsAllowed = await UserNotifier.permission() != .denied
    }

    private func postPressureAlert(_ snapshot: MemorySnapshot) async {
        await refreshProcesses()
        await UserNotifier.post(
            identifier: "memory.pressure",
            title: L("RAM đang căng – áp lực \(snapshot.pressure.title.lowercased())", "RAM under pressure – \(snapshot.pressure.title.lowercased()) pressure"),
            body: Self.alertBody(snapshot, top: topConsumers(3)),
            featureID: featureID
        )
    }

    /// "Đang dùng 20 GB / 24 GB, swap 3 GB. Dùng nhiều nhất: Chrome 5,4 GB, Code 4,8 GB."
    static func alertBody(_ snapshot: MemorySnapshot, top: [MemoryConsumer]) -> String {
        var body = L("Đang dùng \(snapshot.used.formattedMemory) / \(snapshot.total.formattedMemory)", "Using \(snapshot.used.formattedMemory) / \(snapshot.total.formattedMemory)")
        if snapshot.swapUsed > 0 { body += ", swap \(snapshot.swapUsed.formattedMemory)" }
        body += "."
        if !top.isEmpty {
            let list = top.map { "\($0.name) \($0.footprint.formattedMemory)" }.joined(separator: ", ")
            body += L(" Dùng nhiều nhất: \(list).", " Top users: \(list).")
        }
        return body
    }

    // MARK: - Actions

    func quit(_ consumer: MemoryConsumer, force: Bool) async {
        guard !DemoMode.isOn else { report = DemoMode.blockedReport; return }
        do {
            try MemoryActions.quit(consumer, force: force)
            // Give the app a moment to exit before the list refreshes.
            try? await Task.sleep(for: .seconds(1))
            await refreshProcesses()
        } catch {
            report = .failure(consumer.name, error.localizedDescription)
        }
    }

    func purge() async {
        guard !isPurging else { return }
        guard !DemoMode.isOn else { report = DemoMode.blockedReport; return }
        isPurging = true
        defer { isPurging = false }

        let before = MemoryStats.snapshot()
        do {
            try await MemoryActions.purge()
            refreshStats()
            var report = OperationReport(succeededCount: 1, freedBytes: nil, failures: [])
            if let before, let after = snapshot {
                let released = Int64(clamping: after.free) - Int64(clamping: before.free)
                let change = "\(released >= 0 ? "+" : "-")\(UInt64(released.magnitude).formattedMemory)"
                report.note = L("RAM trống thay đổi: \(change). macOS sẽ dần nạp lại cache khi cần.",
                                "Free RAM change: \(change). macOS refills the cache as needed.")
            }
            self.report = report
        } catch {
            report = .failure(L("Giải phóng cache RAM", "Free RAM cache"), error.localizedDescription)
        }
    }
}
