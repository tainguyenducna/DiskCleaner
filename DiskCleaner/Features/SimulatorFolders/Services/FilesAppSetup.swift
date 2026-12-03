import Foundation

enum FilesAppSetupError: LocalizedError {
    case command(String)
    case timedOut(String)

    var errorDescription: String? {
        switch self {
        case .command(let message): message
        case .timedOut(let title): L("Đã mở app Tệp nhưng chưa thấy mục \"\(title)\". Mở app Tệp trong simulator rồi bấm Quét lại.", "The Files app opened but \"\(title)\" has not appeared yet. Open the Files app in the simulator, then press Rescan.")
        }
    }
}

/// Creates "On My iPhone/iPad" on a simulator that never ran the Files app.
///
/// The folder belongs to an app group that iOS creates on first boot and only fills in when the
/// Files app starts, so it cannot be made from the Mac side. This boots the simulator if needed,
/// launches the Files app, waits for the folder, and shuts the simulator down again if it was off.
enum FilesAppSetup {
    static let filesAppBundleID = "com.apple.DocumentsApp"

    static func prepare(_ device: SimulatorDevice, scanner: SimulatorFolderScanner,
                        timeout: Duration = .seconds(30)) async throws -> SimulatorFolder {
        // `--set` lets this work for simulators outside the default set (tests, previews…).
        let set = ["--set", device.url.deletingLastPathComponent().path]
        let wasBooted = scanner.device(at: device.url)?.isBooted ?? device.isBooted

        if !wasBooted {
            // Boots and waits until the simulator has finished starting up.
            try await simctl(set + ["bootstatus", device.udid, "-b"])
        }
        do {
            try await simctl(set + ["launch", device.udid, filesAppBundleID])
            let storage = try await waitForStorage(device, scanner: scanner, timeout: timeout)
            if !wasBooted {
                _ = await Shell.run(Shell.xcrun, ["simctl"] + set + ["shutdown", device.udid])
            }
            return storage
        } catch {
            if !wasBooted {
                _ = await Shell.run(Shell.xcrun, ["simctl"] + set + ["shutdown", device.udid])
            }
            throw error
        }
    }

    private static func waitForStorage(_ device: SimulatorDevice, scanner: SimulatorFolderScanner,
                                       timeout: Duration) async throws -> SimulatorFolder {
        let deadline = ContinuousClock.now + timeout
        while true {
            if let storage = scanner.folders(of: device).first(where: { $0.isInFilesApp && $0.isRoot }) {
                return storage
            }
            guard ContinuousClock.now < deadline else { throw FilesAppSetupError.timedOut(device.localStorageTitle) }
            try await Task.sleep(for: .milliseconds(500))
        }
    }

    private static func simctl(_ arguments: [String]) async throws {
        let output = await Shell.run(Shell.xcrun, ["simctl"] + arguments)
        guard output.status == 0 else {
            throw FilesAppSetupError.command(output.errorMessage(fallback: L("simctl thoát với mã \(output.status)", "simctl exited with code \(output.status)")))
        }
    }
}
