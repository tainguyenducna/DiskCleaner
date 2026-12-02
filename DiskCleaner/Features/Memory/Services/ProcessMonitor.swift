import Darwin
import Foundation

/// Lists running processes with their memory footprint, and groups them by app.
enum ProcessMonitor {
    static func sample() -> [ProcessSample] {
        let capacity = proc_listallpids(nil, 0)
        guard capacity > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: Int(capacity) + 64)
        let count = pids.withUnsafeMutableBufferPointer {
            proc_listallpids($0.baseAddress, Int32($0.count * MemoryLayout<pid_t>.size))
        }
        let ownUID = getuid()
        return pids.prefix(Int(max(count, 0))).compactMap { pid in
            guard pid > 0, let footprint = footprint(of: pid) else { return nil }
            let path = executablePath(of: pid)
            return ProcessSample(
                pid: pid,
                name: name(of: pid, path: path),
                path: path,
                footprint: footprint,
                isOtherUser: owner(of: pid).map { $0 != ownUID } ?? true
            )
        }
    }

    // MARK: - Grouping (pure, unit tested)

    /// Executables under these folders belong to macOS. `/usr/local` is the user's.
    private static let systemPrefixes = ["/System/", "/usr/", "/bin/", "/sbin/", "/Library/Apple/", "/private/", "/Library/PrivilegedHelperTools/"]

    /// Groups helper processes with their app (Chrome renderers with Chrome), largest first.
    static func group(_ samples: [ProcessSample], ownPID: Int32, displayName: (URL) -> String) -> [MemoryConsumer] {
        var apps: [String: [ProcessSample]] = [:]
        var consumers: [MemoryConsumer] = []

        for sample in samples {
            if let bundle = appBundlePath(forExecutable: sample.path) {
                apps[bundle, default: []].append(sample)
            } else {
                consumers.append(MemoryConsumer(
                    id: "pid:\(sample.pid)",
                    name: sample.name,
                    bundleURL: nil,
                    pids: [sample.pid],
                    footprint: sample.footprint,
                    isProtected: sample.pid == ownPID || sample.isOtherUser || isSystemPath(sample.path)
                ))
            }
        }
        for (bundle, members) in apps {
            let url = URL(fileURLWithPath: bundle)
            consumers.append(MemoryConsumer(
                id: bundle,
                name: displayName(url),
                bundleURL: url,
                pids: members.map(\.pid).sorted(),
                footprint: members.reduce(0) { $0 + $1.footprint },
                isProtected: members.contains { $0.pid == ownPID || $0.isOtherUser } || isProtectedApp(bundle)
            ))
        }
        return consumers.sorted { $0.footprint > $1.footprint }
    }

    /// `/Applications/Google Chrome.app/Contents/Frameworks/…/Helper.app/Contents/MacOS/x`
    /// → `/Applications/Google Chrome.app`.
    static func appBundlePath(forExecutable path: String) -> String? {
        guard let range = path.range(of: ".app/") else { return nil }
        return String(path[..<range.lowerBound]) + ".app"
    }

    static func isSystemPath(_ path: String) -> Bool {
        if path.isEmpty { return true }
        if path.hasPrefix("/usr/local/") { return false }
        return systemPrefixes.contains { path.hasPrefix($0) }
    }

    /// Finder, Dock, loginwindow and other parts of macOS live in `/System/Library`.
    /// Apps in `/System/Applications` (Mail, Notes…) can be quit like any app.
    private static func isProtectedApp(_ bundlePath: String) -> Bool {
        bundlePath.hasPrefix("/System/Library/") || bundlePath == Bundle.main.bundleURL.path
    }

    // MARK: - libproc

    private static func footprint(of pid: pid_t) -> UInt64? {
        var info = rusage_info_v4()
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
            }
        }
        return result == 0 ? info.ri_phys_footprint : nil
    }

    private static func executablePath(of pid: pid_t) -> String {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return "" }
        return String(cString: buffer)
    }

    private static func name(of pid: pid_t, path: String) -> String {
        if !path.isEmpty { return (path as NSString).lastPathComponent }
        var buffer = [CChar](repeating: 0, count: 256)
        proc_name(pid, &buffer, UInt32(buffer.count))
        let name = String(cString: buffer)
        return name.isEmpty ? "PID \(pid)" : name
    }

    private static func owner(of pid: pid_t) -> uid_t? {
        var info = proc_bsdshortinfo()
        let size = Int32(MemoryLayout<proc_bsdshortinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDT_SHORTBSDINFO, 0, &info, size) == size else { return nil }
        return info.pbsi_uid
    }
}
