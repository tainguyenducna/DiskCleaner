import Foundation

/// Lists, deletes and erases iOS/watchOS simulators and runtimes through `xcrun simctl`.
enum SimulatorService {
    private struct DeviceList: Decodable {
        let devices: [String: [Device]]
    }

    private struct Device: Decodable {
        let udid: String
        let name: String
        let state: String
        let isAvailable: Bool?
        let dataPathSize: Int64?
    }

    private struct Runtime: Decodable {
        let identifier: String
        let version: String?
        let build: String?
        let sizeBytes: Int64?
        let runtimeIdentifier: String?
        let lastUsedAt: String?
        let deletable: Bool?
    }

    static func scan() async -> [CleanItem] {
        async let devicesOutput = Shell.run(Shell.xcrun, ["simctl", "list", "devices", "-j"])
        async let runtimesOutput = Shell.run(Shell.xcrun, ["simctl", "runtime", "list", "-j"])
        let decoder = JSONDecoder()

        var items: [CleanItem] = []
        var deviceCountByRuntime: [String: Int] = [:]

        if let list = try? decoder.decode(DeviceList.self, from: await devicesOutput.stdout) {
            for (runtimeID, devices) in list.devices {
                deviceCountByRuntime[runtimeID] = devices.count
                for device in devices {
                    let unavailable = device.isAvailable == false
                    var note: String?
                    if unavailable {
                        note = L("Không dùng được nữa (runtime đã bị xóa)", "No longer usable (runtime deleted)")
                    } else if device.state == "Booted" {
                        note = L("Đang chạy – sẽ được tắt trước khi xóa", "Running – it is shut down before deleting")
                    }
                    items.append(CleanItem(
                        id: "sim:" + device.udid,
                        title: device.name,
                        detail: "\(Self.platformName(runtimeID)) · \(device.udid)",
                        category: "Simulator",
                        group: unavailable ? .safe : .review,
                        sizeBytes: device.dataPathSize ?? 0,
                        action: .deleteSimulator(udid: device.udid),
                        note: note
                    ))
                }
            }
        }

        if let runtimes = try? decoder.decode([String: Runtime].self, from: await runtimesOutput.stdout) {
            for runtime in runtimes.values where runtime.deletable != false {
                let runtimeID = runtime.runtimeIdentifier ?? ""
                let deviceCount = deviceCountByRuntime[runtimeID] ?? 0
                let name = runtimeID.isEmpty ? (runtime.version ?? runtime.identifier) : Self.platformName(runtimeID)
                var detail = runtime.build.map { "Build \($0)" } ?? runtime.identifier
                if let lastUsed = Self.formatDate(runtime.lastUsedAt) {
                    detail += L(" · dùng lần cuối \(lastUsed)", " · last used \(lastUsed)")
                }
                items.append(CleanItem(
                    id: "runtime:" + runtime.identifier,
                    title: "Runtime \(name)",
                    detail: detail,
                    category: "Runtime",
                    group: .review,
                    sizeBytes: runtime.sizeBytes ?? 0,
                    action: .deleteRuntime(identifier: runtime.identifier),
                    note: deviceCount > 0 ? L("\(deviceCount) simulator đang dùng runtime này sẽ không chạy được nữa", "\(deviceCount) simulators using this runtime will stop working") : nil
                ))
            }
        }

        return items
    }

    /// `com.apple.CoreSimulator.SimRuntime.iOS-27-0` → `iOS 27.0`
    static func platformName(_ runtimeIdentifier: String) -> String {
        let last = runtimeIdentifier.split(separator: ".").last.map(String.init) ?? runtimeIdentifier
        let parts = last.split(separator: "-")
        guard let platform = parts.first, parts.count > 1 else { return last }
        return "\(platform) \(parts.dropFirst().joined(separator: "."))"
    }

    private static func formatDate(_ iso: String?) -> String? {
        guard let iso, let date = ISO8601DateFormatter().date(from: iso) else { return nil }
        return date.formatted(date: .numeric, time: .omitted)
    }

    // MARK: - Actions

    /// A running simulator cannot be deleted, so a failed delete shuts it down and tries again.
    /// Shutting down first every time would cost one extra `simctl` call per simulator.
    static func deleteSimulator(udid: String) async throws {
        if await Shell.run(Shell.xcrun, ["simctl", "delete", udid]).status == 0 { return }
        _ = await Shell.run(Shell.xcrun, ["simctl", "shutdown", udid])
        try await simctl(["delete", udid])
    }

    static func deleteRuntime(identifier: String) async throws {
        try await simctl(["runtime", "delete", identifier])
    }

    /// Wipes the simulator's apps and data but keeps the device.
    static func erase(udid: String) async throws {
        _ = await Shell.run(Shell.xcrun, ["simctl", "shutdown", udid])
        try await simctl(["erase", udid])
    }

    private static func simctl(_ arguments: [String]) async throws {
        let output = await Shell.run(Shell.xcrun, ["simctl"] + arguments)
        guard output.status == 0 else {
            throw RemovalError.command(output.errorMessage(fallback: L("simctl thoát với mã \(output.status)", "simctl exited with code \(output.status)")))
        }
    }
}
