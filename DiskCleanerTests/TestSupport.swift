import Foundation
@testable import DiskCleaner

/// A throw-away folder that plays the role of the home directory. Symlinks are resolved
/// (`/var` → `/private/var`) because `PathGuard` compares both forms.
final class TempHome {
    let url: URL
    var path: String { url.path }

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("DiskCleanerTests-\(UUID().uuidString)", isDirectory: true)
            .resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }

    /// Creates a file (with `bytes` of data) or, when the path ends with `/`, a folder.
    @discardableResult
    func make(_ relativePath: String, bytes: Int = 16) throws -> URL {
        let target = url.appendingPathComponent(relativePath)
        if relativePath.hasSuffix("/") {
            try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        } else {
            try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(repeating: 1, count: bytes).write(to: target)
        }
        return target
    }

    func rules(protected: [String] = [], fixed: [Rules.FixedItem] = [], folders: [Rules.FolderScan] = []) -> Rules {
        Rules(protectedPaths: protected.map { url.appendingPathComponent($0).path }, fixedItems: fixed, folderScans: folders)
    }
}
