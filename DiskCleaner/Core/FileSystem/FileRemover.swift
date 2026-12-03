import Foundation

/// One way of removing something from disk. Every feature that deletes files goes through
/// `FileRemover`, so the `PathGuard` checks apply everywhere.
enum FileOperation: Hashable, Sendable {
    case removePermanently(URL)
    case moveToTrash(URL)
    /// Deletes the children of a folder but keeps the folder (used for `~/.Trash`).
    case emptyFolder(URL)
    /// An app bundle in `/Applications` or `~/Applications`, moved to the Trash.
    case trashApp(URL)

    var url: URL {
        switch self {
        case .removePermanently(let url), .moveToTrash(let url), .emptyFolder(let url), .trashApp(let url): url
        }
    }

    /// `true` when the space is freed only after the Trash is emptied.
    var goesToTrash: Bool {
        switch self {
        case .moveToTrash, .trashApp: true
        case .removePermanently, .emptyFolder: false
        }
    }
}

enum RemovalError: LocalizedError {
    case blocked(String)
    case command(String)

    var errorDescription: String? {
        switch self {
        case .blocked(let path): L("Đường dẫn được bảo vệ, không xóa: \(path)", "Protected path, not deleted: \(path)")
        case .command(let message): message
        }
    }
}

struct FileRemover: Sendable {
    let pathGuard: PathGuard

    func perform(_ operation: FileOperation) async throws {
        // Sample paths may match real files: demo mode never touches the disk.
        guard !DemoMode.isOn else { throw RemovalError.command(L("Chế độ demo – không xóa gì.", "Demo mode – nothing deleted.")) }
        let fileManager = FileManager.default
        switch operation {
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

        case .trashApp(let url):
            guard pathGuard.isAllowedAppBundle(url) else { throw RemovalError.blocked(url.path) }
            guard fileManager.fileExists(atPath: url.path) else { return }
            do {
                try fileManager.trashItem(at: url, resultingItemURL: nil)
            } catch {
                // Apps owned by root (App Store, installers) need an admin password; Finder asks for it.
                try await trashWithFinder(url)
            }
        }
    }

    private func checkAllowed(_ url: URL) throws {
        guard pathGuard.isAllowed(url) else { throw RemovalError.blocked(url.path.abbreviatingHome) }
    }

    private func trashWithFinder(_ url: URL) async throws {
        let script = [
            "on run argv",
            "tell application \"Finder\" to delete (POSIX file (item 1 of argv) as alias)",
            "end run",
        ]
        let output = await Shell.run("/usr/bin/osascript", script.flatMap { ["-e", $0] } + [url.path])
        guard output.status == 0 else {
            throw RemovalError.command(output.errorMessage(fallback: L("Finder không chuyển được app vào Thùng rác", "Finder could not move the app to the Trash")))
        }
    }
}
