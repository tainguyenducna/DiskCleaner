import Foundation

enum CleanGroup: String, Codable, CaseIterable, Identifiable, Sendable {
    /// Caches that apps rebuild on their own. Deleted permanently.
    case safe
    /// Items holding user data. Files go to the Trash; simulators and runtimes are deleted.
    case review

    var id: String { rawValue }

    var title: String {
        switch self {
        case .safe: L("An toàn – tự tạo lại được", "Safe – rebuilt automatically")
        case .review: L("Cần cân nhắc – có dữ liệu", "Review – contains data")
        }
    }

    var subtitle: String {
        switch self {
        case .safe: L("Xóa vĩnh viễn.", "Deleted permanently.")
        case .review: L("File chuyển vào Thùng rác. Simulator, runtime và Thùng rác thì xóa hẳn.", "Files go to the Trash. Simulators, runtimes and the Trash are deleted for good.")
        }
    }
}

enum CleanAction: Hashable, Sendable {
    case file(FileOperation)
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
            action: .file(group == .safe ? .removePermanently(url) : .moveToTrash(url)),
            note: note
        )
    }

    var fileURL: URL? {
        if case .file(let operation) = action { return operation.url }
        return nil
    }

    var goesToTrash: Bool {
        if case .file(let operation) = action { return operation.goesToTrash }
        return false
    }

    var simulatorUDID: String? {
        if case .deleteSimulator(let udid) = action { return udid }
        return nil
    }

    /// Emptying the Trash must run before anything is moved into it.
    var runsFirst: Bool {
        if case .file(.emptyFolder) = action { return true }
        return false
    }
}
