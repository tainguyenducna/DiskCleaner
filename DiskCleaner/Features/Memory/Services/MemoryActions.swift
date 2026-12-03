import AppKit

enum MemoryActions {
    /// Quits an app the normal way (it may ask to save documents), or force-quits it.
    /// Plain processes get `SIGTERM`, or `SIGKILL` when forced.
    static func quit(_ consumer: MemoryConsumer, force: Bool) throws {
        guard !consumer.isProtected else {
            throw RemovalError.command(L("\(consumer.name) là thành phần hệ thống, không thoát từ đây.", "\(consumer.name) is a system component and cannot be quit from here."))
        }
        if let bundleURL = consumer.bundleURL {
            let path = bundleURL.standardizedFileURL.path
            let running = NSWorkspace.shared.runningApplications.filter {
                $0.bundleURL?.standardizedFileURL.path == path
            }
            if !running.isEmpty {
                for app in running {
                    if force {
                        app.forceTerminate()
                    } else {
                        app.terminate()
                    }
                }
                return
            }
        }
        // Background helpers without an NSRunningApplication, and plain processes.
        let signal = force ? SIGKILL : SIGTERM
        let failed = consumer.pids.filter { kill($0, signal) != 0 }
        if failed.count == consumer.pids.count {
            throw RemovalError.command(L("Không gửi được tín hiệu thoát tới \(consumer.name).", "Could not send the quit signal to \(consumer.name)."))
        }
    }

    /// Runs `/usr/sbin/purge`, which needs an admin password. It drops the file cache only; apps
    /// keep the memory they hold.
    static func purge() async throws {
        let script = "do shell script \"/usr/sbin/purge\" with administrator privileges"
        let output = await Shell.run("/usr/bin/osascript", ["-e", script])
        guard output.status == 0 else {
            throw RemovalError.command(output.errorMessage(fallback: L("purge thoát với mã \(output.status)", "purge exited with code \(output.status)")))
        }
    }
}
