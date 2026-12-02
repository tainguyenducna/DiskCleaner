import Foundation

enum DiskUsage {
    /// Allocated size of each path, keyed by `URL.path`. Paths that cannot be read are missing or partial.
    static func sizes(of urls: [URL]) async -> [String: Int64] {
        var result: [String: Int64] = [:]
        for start in stride(from: 0, to: urls.count, by: 100) {
            let chunk = urls[start..<min(start + 100, urls.count)]
            let output = await Shell.run("/usr/bin/du", ["-sk"] + chunk.map(\.path))
            for line in output.stdoutText.split(separator: "\n") {
                guard let tab = line.firstIndex(of: "\t"), let kilobytes = Int64(line[..<tab]) else { continue }
                result[String(line[line.index(after: tab)...])] = kilobytes * 1024
            }
        }
        return result
    }

    static func size(of url: URL) async -> Int64 {
        await sizes(of: [url])[url.path] ?? 0
    }

    /// Free space as Finder reports it (includes purgeable space).
    static func freeSpace() -> Int64? {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        let values = try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage
    }
}
