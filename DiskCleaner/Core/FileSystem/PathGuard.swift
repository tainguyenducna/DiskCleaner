import Foundation

/// Decides which paths may be scanned or deleted.
///
/// A path is blocked when it is a protected path, lies inside one, or contains one
/// (deleting `~/Library/Developer/Xcode` would also delete `DerivedData`).
struct PathGuard: Sendable {
    /// Always protected, whatever `rules.json` says. Relative to `home`.
    private static let builtInProtected = ["Library/Developer/Xcode/DerivedData"]

    private let protectedPaths: [String]
    private let home: String
    /// Protected folders whose contents may be deleted (the folder itself and its parents stay
    /// blocked). See `openingContents(of:)`.
    private var openFolders: Set<String> = []

    /// `home` is injectable so tests can work inside a temporary folder.
    init(rules: Rules, home: String = NSHomeDirectory()) {
        self.home = home
        let builtIn = Self.builtInProtected.map { home + "/" + $0 }
        protectedPaths = (builtIn + rules.protectedPaths.map(\.expandingTilde))
            .map { URL(fileURLWithPath: $0).standardizedFileURL.path }
    }

    /// A copy that may delete what is inside the protected `folder`, but still never `folder`
    /// itself, its parents, or any other protected path. Only the DerivedData feature uses it;
    /// every other screen keeps DerivedData fully protected.
    func openingContents(of folder: URL) -> PathGuard {
        var copy = self
        copy.openFolders.insert(folder.standardizedFileURL.path)
        return copy
    }

    func isAllowed(_ url: URL) -> Bool {
        let candidates = [url.standardizedFileURL.path, url.resolvingSymlinksInPath().path]
        return candidates.allSatisfy(isAllowed(path:))
    }

    /// An app bundle that may be uninstalled: a real (non-symlink) `.app` in `/Applications` or
    /// `~/Applications`, not nested in another bundle, not protected by SIP and not DiskCleaner itself.
    func isAllowedAppBundle(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.path
        guard url.pathExtension == "app",
              path == url.resolvingSymlinksInPath().path,
              !url.deletingLastPathComponent().path.contains(".app"),
              path != Bundle.main.bundleURL.standardizedFileURL.path
        else { return false }

        let roots = ["/Applications/", home + "/Applications/"]
        guard roots.contains(where: { path.hasPrefix($0) }), !Self.isSystemProtected(path) else { return false }
        return !path.hasPrefix(home + "/") || isAllowed(path: path)
    }

    private func isAllowed(path: String) -> Bool {
        if path == "/" || path == home || !path.hasPrefix(home + "/") {
            return false
        }
        return !protectedPaths.contains { protected in
            if openFolders.contains(protected) {
                return path == protected || protected.hasPrefix(path + "/")
            }
            return path == protected
                || path.hasPrefix(protected + "/")
                || protected.hasPrefix(path + "/")
        }
    }

    /// Apps such as Safari carry the `restricted` flag and cannot be removed even by root.
    private static func isSystemProtected(_ path: String) -> Bool {
        var info = stat()
        guard lstat(path, &info) == 0 else { return true }
        return info.st_flags & UInt32(SF_RESTRICTED) != 0
    }
}
