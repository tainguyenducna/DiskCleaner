import Foundation

enum Shell {
    struct Output: Sendable {
        let status: Int32
        let stdout: Data
        let stderr: String

        var stdoutText: String { String(decoding: stdout, as: UTF8.self) }

        /// Trimmed stderr, or `fallback` when the tool printed nothing.
        func errorMessage(fallback: String) -> String {
            let message = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            return message.isEmpty ? fallback : message
        }
    }

    static let xcrun = "/usr/bin/xcrun"

    /// Runs a tool off the main thread and returns its output once it exits.
    static func run(_ tool: String, _ arguments: [String]) async -> Output {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: tool)
                process.arguments = arguments
                let stdoutPipe = Pipe()
                let stderrPipe = Pipe()
                process.standardOutput = stdoutPipe
                process.standardError = stderrPipe

                do {
                    try process.run()
                } catch {
                    continuation.resume(returning: Output(status: -1, stdout: Data(), stderr: error.localizedDescription))
                    return
                }

                // Drain both pipes concurrently so a full stderr buffer cannot block the process.
                var stderrData = Data()
                let group = DispatchGroup()
                group.enter()
                DispatchQueue.global(qos: .userInitiated).async {
                    stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
                    group.leave()
                }
                let stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
                group.wait()
                process.waitUntilExit()

                continuation.resume(returning: Output(
                    status: process.terminationStatus,
                    stdout: stdoutData,
                    stderr: String(decoding: stderrData, as: UTF8.self)
                ))
            }
        }
    }
}
