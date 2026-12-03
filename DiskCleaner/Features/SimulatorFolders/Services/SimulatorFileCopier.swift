import Foundation

enum CopyError: LocalizedError, Equatable {
    case sameLocation
    case intoItself
    case emptyName
    case invalidName
    case alreadyExists(String)

    var errorDescription: String? {
        switch self {
        case .sameLocation: "File đã nằm sẵn trong thư mục này"
        case .intoItself: "Không copy được một thư mục vào bên trong chính nó"
        case .emptyName: "Chưa nhập tên thư mục"
        case .invalidName: "Tên thư mục không được chứa \"/\" hay \":\", không bắt đầu bằng dấu chấm"
        case .alreadyExists(let name): "Đã có \"\(name)\" trong thư mục này"
        }
    }
}

/// Copies files and folders dropped from Finder into a simulator folder.
struct SimulatorFileCopier: Sendable {
    enum ConflictPolicy: Sendable {
        /// Copy as `name 2.ext`, like Finder's "Keep Both".
        case keepBoth
        /// Move the existing item to the Trash, then copy.
        case replace
    }

    /// Takes the existing item out of the way when replacing. Goes through `FileRemover` so the
    /// `PathGuard` rules apply; tests pass their own.
    var discard: @Sendable (URL) async throws -> Void

    static func live() -> SimulatorFileCopier {
        let remover = FileRemover(pathGuard: PathGuard(rules: RulesStore.load().rules))
        return SimulatorFileCopier { try await remover.perform(.moveToTrash($0)) }
    }

    /// Sources whose name already exists in `folder` (except a source that is that very item).
    static func conflicts(_ sources: [URL], in folder: URL) -> [URL] {
        sources.filter { source in
            let destination = folder.appendingPathComponent(source.lastPathComponent)
            return destination.standardizedFileURL != source.standardizedFileURL
                && FileManager.default.fileExists(atPath: destination.path)
        }
    }

    /// `report.pdf` → `report 2.pdf`, `report 3.pdf`… The first name not taken in `folder`.
    static func uniqueDestination(for name: String, in folder: URL,
                                  exists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }) -> URL {
        let first = folder.appendingPathComponent(name)
        guard exists(first.path) else { return first }
        let ext = (name as NSString).pathExtension
        let base = (name as NSString).deletingPathExtension
        var index = 2
        while true {
            let candidate = folder.appendingPathComponent(ext.isEmpty ? "\(base) \(index)" : "\(base) \(index).\(ext)")
            if !exists(candidate.path) { return candidate }
            index += 1
        }
    }

    /// Creates `name` inside `parent` and returns it. The name is trimmed; names the Files app
    /// would hide or reject are refused.
    @discardableResult
    static func createFolder(named name: String, in parent: URL) throws -> URL {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw CopyError.emptyName }
        guard !name.hasPrefix("."), !name.contains("/"), !name.contains(":") else { throw CopyError.invalidName }
        let folder = parent.appendingPathComponent(name, isDirectory: true)
        guard !FileManager.default.fileExists(atPath: folder.path) else { throw CopyError.alreadyExists(name) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        return folder
    }

    /// Copies `source` into `folder` and returns where it landed.
    @discardableResult
    func copy(_ source: URL, into folder: URL, policy: ConflictPolicy) async throws -> URL {
        let source = source.standardizedFileURL
        let folder = folder.standardizedFileURL
        var destination = folder.appendingPathComponent(source.lastPathComponent)

        if destination == source { throw CopyError.sameLocation }
        if folder.path == source.path || folder.path.hasPrefix(source.path + "/") { throw CopyError.intoItself }

        if FileManager.default.fileExists(atPath: destination.path) {
            switch policy {
            case .keepBoth:
                destination = Self.uniqueDestination(for: source.lastPathComponent, in: folder)
            case .replace:
                // The old item stays in the Trash if the copy fails, so nothing is lost.
                try await discard(destination)
            }
        }
        try FileManager.default.copyItem(at: source, to: destination)
        return destination
    }
}
