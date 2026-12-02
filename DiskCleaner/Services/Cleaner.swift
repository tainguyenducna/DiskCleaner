import Foundation

enum CleanError: LocalizedError {
    case blocked(String)
    case command(String)

    var errorDescription: String? {
        switch self {
        case .blocked(let path): "Đường dẫn được bảo vệ, không xóa: \(path)"
        case .command(let message): message
        }
    }
}

struct Cleaner: Sendable {
    let pathGuard: PathGuard

    func perform(_ action: CleanAction) async throws {
        let fileManager = FileManager.default
        switch action {
        case .removePermanently(let url):
            try checkAllowed(url)
            guard fileManager.fileExists(atPath: url.path) else { return }
            try fileManager.removeItem(at: url)

        case .moveToTrash(let url):
            try checkAllowed(url)
            guard fileManager.fileExists(atPath: url.path) else { return }
            try fileManager.trashItem(at: url, resultingItemURL: nil)

        case .emptyFolder(let url):
            var firstError: Error?
            for child in try fileManager.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: []) {
                do {
                    try fileManager.removeItem(at: child)
                } catch {
                    firstError = firstError ?? error
                }
            }
            if let firstError { throw firstError }

        case .deleteSimulator(let udid):
            try await simctl(["delete", udid])

        case .deleteRuntime(let identifier):
            try await simctl(["runtime", "delete", identifier])
        }
    }

    /// Wipes the simulator's apps and data but keeps the device.
    func eraseSimulator(udid: String) async throws {
        _ = await Shell.run(Shell.xcrun, ["simctl", "shutdown", udid])
        try await simctl(["erase", udid])
    }

    private func checkAllowed(_ url: URL) throws {
        guard pathGuard.isAllowed(url) else { throw CleanError.blocked(url.path.abbreviatingHome) }
    }

    private func simctl(_ arguments: [String]) async throws {
        let output = await Shell.run(Shell.xcrun, ["simctl"] + arguments)
        guard output.status == 0 else {
            let message = output.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw CleanError.command(message.isEmpty ? "simctl thoát với mã \(output.status)" : message)
        }
    }
}
