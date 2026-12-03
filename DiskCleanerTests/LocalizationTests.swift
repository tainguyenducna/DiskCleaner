import Foundation
import Testing
@testable import DiskCleaner

@Suite("Localization")
struct LocalizationTests {
    @Test func defaultsToVietnamese() {
        #expect(AppLanguage.defaultLanguage == .vi)
        #expect(AppLanguage.stored(nil) == .vi)
        #expect(AppLanguage.stored("fr") == .vi)
    }

    @Test func readsStoredLanguage() {
        for language in AppLanguage.allCases {
            #expect(AppLanguage.stored(language.rawValue) == language)
        }
    }

    /// Tests check Vietnamese texts, so they always run in Vietnamese.
    @Test func testsRunInVietnamese() {
        #expect(Localization.shared.language == .vi)
        #expect(L("Quét", "Scan") == "Quét")
    }

    @Test func languageCanChange() {
        let localization = Localization(language: .vi)
        localization.language = .en
        #expect(localization.language == .en)
    }

    @Test func datesFollowTheLanguage() {
        #expect(AppLanguage.vi.locale.identifier == "vi_VN")
        #expect(AppLanguage.en.locale.identifier == "en_US")
    }
}
