import Foundation

/// Result of a batch of operations, shown in `ReportView`.
struct OperationReport: Identifiable {
    struct Failure: Identifiable {
        let id = UUID()
        let title: String
        let message: String
    }

    let id = UUID()
    let succeededCount: Int
    /// Change of free disk space, `nil` when not measured.
    let freedBytes: Int64?
    let failures: [Failure]
    /// Extra line shown under the count, e.g. how much RAM was released.
    var note: String?

    static func failure(_ title: String, _ message: String) -> OperationReport {
        OperationReport(succeededCount: 0, freedBytes: nil, failures: [.init(title: title, message: message)])
    }
}

/// Runs operations one by one, collecting failures instead of stopping at the first one.
enum OperationRunner {
    struct Outcome {
        /// IDs of the items that succeeded.
        var succeeded: Set<String> = []
        var failures: [OperationReport.Failure] = []
        var freedBytes: Int64?

        var report: OperationReport {
            OperationReport(succeededCount: succeeded.count, freedBytes: freedBytes, failures: failures)
        }
    }

    static func run<Item>(
        _ items: [Item],
        id: (Item) -> String,
        title: (Item) -> String,
        perform: (Item) async throws -> Void
    ) async -> Outcome {
        let before = DiskUsage.freeSpace()
        var outcome = Outcome()
        for item in items {
            do {
                try await perform(item)
                outcome.succeeded.insert(id(item))
            } catch {
                outcome.failures.append(.init(title: title(item), message: error.localizedDescription))
            }
        }
        outcome.freedBytes = before.flatMap { old in DiskUsage.freeSpace().map { $0 - old } }
        return outcome
    }
}
