import Foundation

extension Int64 {
    var formattedBytes: String {
        ByteCountFormatter.string(fromByteCount: self, countStyle: .file)
    }
}

extension UInt64 {
    /// RAM sizes use binary units, like Activity Monitor.
    var formattedMemory: String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: self), countStyle: .memory)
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

extension Date {
    /// "3 tháng trước" / "3 months ago", in the app's language.
    var relativeText: String {
        formatted(.relative(presentation: .named).locale(Localization.shared.language.locale))
    }
}

extension Date {
    /// When a scan ran: "Quét lúc 10:24" today, "Quét lúc 10:24 · 02/12" on another day.
    var scanTimeText: String {
        let time = Self.fixedFormat("HH:mm").string(from: self)
        guard !Calendar.current.isDateInToday(self) else { return L("Quét lúc \(time)", "Scanned at \(time)") }
        let day = Self.fixedFormat("dd/MM").string(from: self)
        return L("Quét lúc \(time) · \(day)", "Scanned at \(time) · \(day)")
    }

    private static func fixedFormat(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = format
        return formatter
    }
}
