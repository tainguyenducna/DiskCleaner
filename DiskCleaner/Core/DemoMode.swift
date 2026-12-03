import Foundation

/// `--demo` launch argument: every screen shows made-up sample data instead of reading this Mac,
/// and nothing is deleted, copied, quit or purged. Used for the README screenshots.
///
///     open DiskCleaner.app --args --demo
enum DemoMode {
    static let isOn = ProcessInfo.processInfo.arguments.contains("--demo")

    /// Shown instead of doing anything.
    static var blockedReport: OperationReport {
        .failure(L("Chế độ demo", "Demo mode"), L("Dữ liệu chỉ là mẫu, không có gì trên máy bị thay đổi.",
                                                   "The data is a sample; nothing on this Mac was changed."))
    }

    /// A path under the user's home, shown as `~/…`. Sample files do not exist.
    static func home(_ path: String) -> URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(path)
    }

    static func gigabytes(_ value: Double) -> Int64 { Int64(value * 1_000_000_000) }
    static func megabytes(_ value: Double) -> Int64 { Int64(value * 1_000_000) }

    static func ago(minutes: Double = 0, hours: Double = 0, days: Double = 0) -> Date {
        Date().addingTimeInterval(-(minutes * 60 + hours * 3_600 + days * 86_400))
    }
}
