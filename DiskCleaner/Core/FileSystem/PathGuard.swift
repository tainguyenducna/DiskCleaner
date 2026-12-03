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

    /// A copy that may delete what is inside `folder`, but still never `folder` itself, its
    /// parents, or any other protected path. Only the DerivedData feature uses it; every other
    /// screen keeps DerivedData fully protected.
    ///
    /// `folder` may lie outside the home folder (a custom DerivedData location on another disk).
    /// It is ignored when it is too close to the root to be a build folder (`/`, `/Volumes/SSD`,
    /// `/Users`) or when it is the home folder or one of its parents.
    func openingContents(of folder: URL) -> PathGuard {
        var copy = self
        for path in [folder.standardizedFileURL.path, folder.resolvingSymlinksInPath().path]
        where Self.canOpen(path, home: home) {
            copy.openFolders.insert(path)
        }
        return copy
    }

    private static func canOpen(_ path: String, home: String) -> Bool {
        path.split(separator: "/").count >= 3 && path != home && !home.hasPrefix(path + "/")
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
        if path == "/" || path == home { return false }
        let insideOpenFolder = openFolders.contains { path.hasPrefix($0 + "/") }
        guard path.hasPrefix(home + "/") || insideOpenFolder else { return false }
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
