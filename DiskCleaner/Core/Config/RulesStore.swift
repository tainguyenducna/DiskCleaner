import Foundation

/// Keeps the editable copy of `rules.json` in `~/Library/Application Support/DiskCleaner`.
enum RulesStore {
    static var userRulesURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DiskCleaner", isDirectory: true)
            .appendingPathComponent("rules.json")
    }

    private static var bundledRulesURL: URL? {
        Bundle.main.url(forResource: "rules", withExtension: "json")
    }

    /// Loads the user's rules, creating them from the bundled defaults on first run. The copy is
    /// brought up to date with the defaults (see `Rules.updated(from:)`): the bundled protected
    /// paths always apply, and unchanged entries get their English texts.
    /// Falls back to the defaults, with an error message, when the user's file is invalid.
    static func load() -> (rules: Rules, error: String?) {
        let fileManager = FileManager.default
        let url = userRulesURL
        if !fileManager.fileExists(atPath: url.path) {
            resetToDefault()
        }
        let defaults = bundledRules()
        do {
            let rules = try JSONDecoder().decode(Rules.self, from: Data(contentsOf: url))
            return (rules.updated(from: defaults), nil)
        } catch {
            return (defaults, L("Không đọc được \(url.path.abbreviatingHome): \(error). Đang dùng cấu hình mặc định.", "Cannot read \(url.path.abbreviatingHome): \(error). Using the default configuration."))
        }
    }

    static func resetToDefault() {
        guard let source = bundledRulesURL else { return }
        let fileManager = FileManager.default
        let url = userRulesURL
        try? fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? fileManager.removeItem(at: url)
        try? fileManager.copyItem(at: source, to: url)
    }

    private static func bundledRules() -> Rules {
        guard let url = bundledRulesURL,
              let data = try? Data(contentsOf: url),
              let rules = try? JSONDecoder().decode(Rules.self, from: data)
        else { return .empty }
        return rules
    }
}
