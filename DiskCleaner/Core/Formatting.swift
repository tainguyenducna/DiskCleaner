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
    /// "3 tháng trước"
    var relativeVietnamese: String {
        formatted(.relative(presentation: .named).locale(Locale(identifier: "vi_VN")))
    }
}
