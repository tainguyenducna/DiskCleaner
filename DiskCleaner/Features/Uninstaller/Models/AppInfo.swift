import Foundation

/// Where an app keeps a file in `~/Library`. Decides how the file is deleted and how it is grouped on screen.
enum RelatedFileKind: String, CaseIterable, Sendable {
    case bundle
    case caches
    case logs
    case appSupport
    case preferences
    case containers
    case groupContainers
    case savedState
    case webData
    case launchAgents

    var title: String {
        switch self {
        case .bundle: L("Ứng dụng", "Application")
        case .caches: L("Bộ nhớ đệm (Cache)", "Caches")
        case .logs: "Log"
        case .appSupport: L("Dữ liệu ứng dụng", "Application Support")
        case .preferences: L("Tùy chọn (Preferences)", "Preferences")
        case .containers: "Container (app sandbox)"
        case .groupContainers: "Group Container"
        case .savedState: L("Trạng thái cửa sổ", "Saved window state")
        case .webData: L("Dữ liệu web (cookie, WebKit)", "Web data (cookies, WebKit)")
        case .launchAgents: L("Chạy nền (LaunchAgents)", "Background (LaunchAgents)")
        }
    }

    var systemImage: String {
        switch self {
        case .bundle: "square.grid.2x2"
        case .caches: "archivebox"
        case .logs: "doc.text"
        case .appSupport: "folder"
        case .preferences: "gearshape"
        case .containers, .groupContainers: "shippingbox"
        case .savedState: "macwindow"
        case .webData: "globe"
        case .launchAgents: "bolt.horizontal"
        }
    }

    /// Caches and logs are rebuilt by apps, so they skip the Trash.
    var removesPermanently: Bool { self == .caches || self == .logs }
}

struct RelatedFile: Identifiable, Hashable, Sendable {
    /// How the file was traced to its app.
    enum Match: Hashable, Sendable {
        /// Name starts with the app's bundle ID (or a helper's). Reliable.
        case bundleID
        /// Folder named exactly like the app, e.g. `Application Support/Code` for VS Code.
        case appName
        /// Only the vendor prefix matches, e.g. `group.com.shazam`. Not selected by default.
        case vendor
    }

    var id: String { url.path }
    let url: URL
    let kind: RelatedFileKind
    var sizeBytes: Int64 = 0
    var match: Match = .bundleID

    var isUncertain: Bool { match == .vendor }

    var matchNote: String? {
        switch match {
        case .bundleID: nil
        case .appName: L("Khớp theo tên app", "Matched by app name")
        case .vendor: L("Chỉ khớp theo nhà phát triển – kiểm tra trước khi xóa", "Matched by developer only – check before deleting")
        }
    }

    var operation: FileOperation {
        switch kind {
        case .bundle: .trashApp(url)
        case _ where kind.removesPermanently: .removePermanently(url)
        default: .moveToTrash(url)
        }
    }
}

struct InstalledApp: Identifiable, Hashable, Sendable {
    var id: String { url.path }
    let url: URL
    let name: String
    let bundleID: String
    let version: String?
    let lastUsed: Date?
    let isAppStore: Bool
    var bundleSize: Int64 = 0
    /// Files in `~/Library`, without the bundle itself.
    var files: [RelatedFile] = []

    var bundleFile: RelatedFile { RelatedFile(url: url, kind: .bundle, sizeBytes: bundleSize) }
    var allFiles: [RelatedFile] { [bundleFile] + files }
    var dataSize: Int64 { files.reduce(0) { $0 + $1.sizeBytes } }
    var totalSize: Int64 { bundleSize + dataSize }

    /// Not opened for 90 days. Apps without a recorded date are not counted.
    var isRarelyUsed: Bool {
        guard let lastUsed else { return false }
        return lastUsed < Date().addingTimeInterval(-90 * 86_400)
    }
}

/// Files left in `~/Library` by an app that is no longer installed, grouped by bundle ID.
struct LeftoverGroup: Identifiable, Hashable, Sendable {
    /// Lower-cased bundle ID.
    let id: String
    /// The bundle ID as written on disk, e.g. `com.tencent.xinWeChat`.
    let displayName: String
    var files: [RelatedFile]
    /// An installed app from the same vendor. The files may be shared with it, so they are not
    /// included in "select all".
    var sameVendorApp: String?

    var sizeBytes: Int64 { files.reduce(0) { $0 + $1.sizeBytes } }
}
