import Foundation

enum CleanGroup: String, Codable, CaseIterable, Identifiable, Sendable {
    /// Caches that apps rebuild on their own. Deleted permanently.
    case safe
    /// Items holding user data. Files go to the Trash; simulators and runtimes are deleted.
    case review

    var id: String { rawValue }

    var title: String {
        switch self {
        case .safe: "An toàn – tự tạo lại được"
        case .review: "Cần cân nhắc – có dữ liệu"
        }
    }

    var subtitle: String {
        switch self {
        case .safe: "Xóa vĩnh viễn."
        case .review: "File chuyển vào Thùng rác. Simulator, runtime và Thùng rác thì xóa hẳn."
        }
    }
}

enum CleanAction: Hashable, Sendable {
    case removePermanently(URL)
    case moveToTrash(URL)
    case emptyFolder(URL)
    case deleteSimulator(udid: String)
    case deleteRuntime(identifier: String)
}

struct CleanItem: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let detail: String
    let category: String
    let group: CleanGroup
    let sizeBytes: Int64
    let action: CleanAction
    var note: String?
    var isAccessible = true

    /// Builds an item for a file or folder. The action follows the group.
    static func path(
        _ url: URL,
        title: String,
        category: String,
        group: CleanGroup,
        sizeBytes: Int64,
        note: String? = nil
    ) -> CleanItem {
        CleanItem(
            id: "path:" + url.path,
            title: title,
            detail: url.path.abbreviatingHome,
            category: category,
            group: group,
            sizeBytes: sizeBytes,
            action: group == .safe ? .removePermanently(url) : .moveToTrash(url),
            note: note
        )
    }

    var fileURL: URL? {
        switch action {
        case .removePermanently(let url), .moveToTrash(let url), .emptyFolder(let url): url
        case .deleteSimulator, .deleteRuntime: nil
        }
    }

    var simulatorUDID: String? {
        if case .deleteSimulator(let udid) = action { return udid }
        return nil
    }

    /// Emptying the Trash must run before anything is moved into it.
    var runsFirst: Bool {
        if case .emptyFolder = action { return true }
        return false
    }
}

extension Int64 {
    var formattedBytes: String {
        ByteCountFormatter.string(fromByteCount: self, countStyle: .file)
    }
}

extension String {
    var abbreviatingHome: String {
        (self as NSString).abbreviatingWithTildeInPath
    }

    var expandingTilde: String {
        (self as NSString).expandingTildeInPath
    }
}
