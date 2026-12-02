import Foundation

/// Decides when a memory pressure reading deserves a notification.
///
/// - Pressure must stay above normal for `requiredSamples` readings in a row, so a short spike
///   (opening a big file) does not notify.
/// - After a notification, the same level is not reported again for `cooldown`; a rise from
///   warning to critical is reported straight away.
struct PressureAlertPolicy {
    var requiredSamples = 3
    var cooldown: TimeInterval = 15 * 60

    private(set) var consecutiveHigh = 0
    private(set) var lastAlert: (date: Date, pressure: MemoryPressure)?

    mutating func shouldAlert(for pressure: MemoryPressure, at now: Date = Date()) -> Bool {
        guard pressure != .normal else {
            consecutiveHigh = 0
            return false
        }
        consecutiveHigh += 1
        guard consecutiveHigh >= requiredSamples else { return false }

        if let last = lastAlert {
            let escalated = pressure.rawValue > last.pressure.rawValue
            let cooledDown = now.timeIntervalSince(last.date) >= cooldown
            guard escalated || cooledDown else { return false }
        }
        lastAlert = (now, pressure)
        return true
    }
}
