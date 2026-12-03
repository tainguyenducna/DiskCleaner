import Foundation

/// macOS memory pressure, from `kern.memorystatus_vm_pressure_level`.
enum MemoryPressure: Int, Sendable {
    case normal = 1
    case warning = 2
    case critical = 4

    var title: String {
        switch self {
        case .normal: L("Bình thường", "Normal")
        case .warning: L("Cao", "High")
        case .critical: L("Nghiêm trọng", "Critical")
        }
    }
}

/// One reading of system memory, split the way Activity Monitor does.
struct MemorySnapshot: Sendable {
    let date: Date
    let total: UInt64
    /// Memory apps allocated themselves (anonymous, not purgeable).
    let appMemory: UInt64
    /// Kernel memory that cannot be compressed or paged out.
    let wired: UInt64
    /// Memory held by the compressor.
    let compressed: UInt64
    /// File cache and purgeable memory; macOS hands it back to apps on demand.
    let cachedFiles: UInt64
    let swapUsed: UInt64
    let pressure: MemoryPressure

    /// "Memory Used" in Activity Monitor.
    var used: UInt64 { appMemory + wired + compressed }
    var free: UInt64 { total > used + cachedFiles ? total - used - cachedFiles : 0 }
    var usedFraction: Double { total == 0 ? 0 : Double(used) / Double(total) }
}

/// One process as read from `libproc`.
struct ProcessSample: Sendable, Equatable {
    let pid: Int32
    let name: String
    /// Executable path; empty when it cannot be read.
    let path: String
    /// Physical footprint, the "Memory" column in Activity Monitor.
    let footprint: UInt64
    /// Owned by another user (root, system daemons).
    let isOtherUser: Bool
}

/// An app with all its helper processes, or a single process outside any app.
struct MemoryConsumer: Identifiable, Sendable, Equatable {
    /// Bundle path for apps, `pid:<n>` for single processes.
    let id: String
    let name: String
    /// Outermost `.app` bundle, `nil` for plain processes.
    let bundleURL: URL?
    let pids: [Int32]
    let footprint: UInt64
    /// System or other-user processes, and DiskCleaner itself: shown but cannot be quit here.
    let isProtected: Bool

    var isApp: Bool { bundleURL != nil }
}
