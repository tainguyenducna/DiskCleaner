import Foundation

/// Decides which paths may be scanned or deleted.
///
/// A path is blocked when it is a protected path, lies inside one, or contains one
/// (deleting `~/Library/Developer/Xcode` would also delete `DerivedData`).
struct PathGuard: Sendable {
    /// Always protected, whatever `rules.json` says.
    private static let builtInProtected = ["~/Library/Developer/Xcode/DerivedData"]

    private let protectedPaths: [String]
    private let home = NSHomeDirectory()

    init(rules: Rules) {
        protectedPaths = (Self.builtInProtected + rules.protectedPaths)
            .map { URL(fileURLWithPath: $0.expandingTilde).standardizedFileURL.path }
    }

    func isAllowed(_ url: URL) -> Bool {
        let candidates = [url.standardizedFileURL.path, url.resolvingSymlinksInPath().path]
        return candidates.allSatisfy(isAllowed(path:))
    }

    private func isAllowed(path: String) -> Bool {
        if path == "/" || path == home || !path.hasPrefix(home + "/") {
            return false
        }
        return !protectedPaths.contains { protected in
            path == protected
                || path.hasPrefix(protected + "/")
                || protected.hasPrefix(path + "/")
        }
    }
}
