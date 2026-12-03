import Foundation
import Observation

/// Language of the interface. Strings are written in pairs where they are used, `L("Quét", "Scan")`,
/// so the two languages stay side by side and nothing needs a string catalog.
enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case vi, en

    static let storageKey = "app.language"
    static let defaultLanguage = AppLanguage.vi

    var id: String { rawValue }

    /// Name of the language in itself, so it reads right whatever is selected.
    var title: String {
        switch self {
        case .vi: "Tiếng Việt"
        case .en: "English"
        }
    }

    var shortTitle: String { rawValue.uppercased() }

    /// For dates ("3 tháng trước" / "3 months ago").
    var locale: Locale { Locale(identifier: self == .vi ? "vi_VN" : "en_US") }

    /// Unknown or missing values fall back to Vietnamese.
    static func stored(_ raw: String?) -> AppLanguage {
        raw.flatMap(AppLanguage.init(rawValue:)) ?? defaultLanguage
    }
}

/// The current language. Observable, so a view that shows an `L(...)` string redraws when it
/// changes; readable from any thread, since scanners build some texts (notes, errors) off the main actor.
@Observable
final class Localization: @unchecked Sendable {
    static let shared = Localization()

    @ObservationIgnored private let lock = NSLock()
    @ObservationIgnored private var storedLanguage: AppLanguage

    init(language: AppLanguage? = nil) {
        // Unit tests check Vietnamese texts, whatever the user picked in the app.
        let isRunningTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        storedLanguage = language
            ?? (isRunningTests ? .vi : AppLanguage.stored(UserDefaults.standard.string(forKey: AppLanguage.storageKey)))
    }

    var language: AppLanguage {
        get {
            access(keyPath: \.language)
            return lock.withLock { storedLanguage }
        }
        set {
            guard newValue != language else { return }
            withMutation(keyPath: \.language) {
                lock.withLock { storedLanguage = newValue }
            }
        }
    }
}

/// The text in the current language: `L("Quét", "Scan")`.
func L(_ vi: String, _ en: String) -> String {
    Localization.shared.language == .en ? en : vi
}
