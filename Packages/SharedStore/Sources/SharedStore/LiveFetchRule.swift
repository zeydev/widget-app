import Foundation

/// When a Home Screen widget fetches its own live values. Without this a
/// widget waits for iOS to wake the app, which can take hours.
public enum LiveFetchRule {
    /// Weather has no interval of its own.
    public static let weatherMinutes = 30

    /// Due once the interval has passed. A failed try waits five minutes.
    public static func isDue(
        fetchedAt: Date?, lastAttemptAt: Date?, lastAttemptSucceeded: Bool, minutes: Int, now: Date
    ) -> Bool {
        if !lastAttemptSucceeded, let lastAttemptAt, now.timeIntervalSince(lastAttemptAt) < 300 { return false }
        guard let fetchedAt else { return true }
        return now.timeIntervalSince(fetchedAt) >= TimeInterval(minutes) * 60
    }

    /// When the widget should run again: at the next due time, and never
    /// within fifteen minutes, because iOS gives each widget a daily budget.
    public static func nextRun(fetchedAt: Date?, minutes: Int, now: Date) -> Date {
        let due = (fetchedAt ?? now).addingTimeInterval(TimeInterval(minutes) * 60)
        return max(due, now.addingTimeInterval(15 * 60))
    }
}
