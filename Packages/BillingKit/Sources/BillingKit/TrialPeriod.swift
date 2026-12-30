import Foundation

/// A free-trial length read from the store's introductory offer.
///
/// BillingKit derives this from `StoreProduct.introductoryDiscount` only when
/// the offer is a free trial, so paywall copy and trial dates never hardcode a
/// duration. Prices and trial availability still come from the store.
public struct TrialPeriod: Equatable, Sendable {
    public enum Unit: String, Sendable, Equatable {
        case day, week, month, year
    }

    /// Store period value, for example 1 for one week.
    public let value: Int
    public let unit: Unit
    /// `StoreProductDiscount.numberOfPeriods`; one for a standard free trial.
    public let count: Int

    public init(value: Int, unit: Unit, count: Int = 1) {
        self.value = max(1, value)
        self.unit = unit
        self.count = max(1, count)
    }

    /// Exact day count for day/week periods; nil for calendar months/years.
    public var totalDays: Int? {
        switch unit {
        case .day: return value * count
        case .week: return value * count * 7
        case .month, .year: return nil
        }
    }

    /// Human duration such as "7 days", "1 month" or "2 weeks".
    public var durationText: String {
        let total = value * count
        switch unit {
        case .day:
            return Self.countText(total, singular: "day", plural: "days")
        case .week:
            // A one-week trial reads more naturally in days on the paywall.
            if let days = totalDays {
                return Self.countText(days, singular: "day", plural: "days")
            }
            return Self.countText(total, singular: "week", plural: "weeks")
        case .month:
            return Self.countText(total, singular: "month", plural: "months")
        case .year:
            return Self.countText(total, singular: "year", plural: "years")
        }
    }

    /// Leading adjective for button copy, for example "7-day" or "2-month".
    public var lengthAdjective: String {
        if let days = totalDays {
            return "\(days)-day"
        }
        let total = value * count
        switch unit {
        case .month: return "\(total)-month"
        case .year: return "\(total)-year"
        case .day, .week: return "\(total)-day"
        }
    }

    /// Calendar end date for a trial starting at `start`.
    public func endDate(from start: Date, calendar: Calendar = .current) -> Date? {
        let amount = value * count
        switch unit {
        case .day: return calendar.date(byAdding: .day, value: amount, to: start)
        case .week: return calendar.date(byAdding: .weekOfYear, value: amount, to: start)
        case .month: return calendar.date(byAdding: .month, value: amount, to: start)
        case .year: return calendar.date(byAdding: .year, value: amount, to: start)
        }
    }

    /// Two days before the trial ends when that instant is still in the future.
    public func reminderDate(from start: Date, calendar: Calendar = .current) -> Date? {
        guard let end = endDate(from: start, calendar: calendar) else { return nil }
        return TrialReminder.date(before: end, now: start, calendar: calendar)
    }

    private static func countText(_ count: Int, singular: String, plural: String) -> String {
        "\(count) \(count == 1 ? singular : plural)"
    }
}

/// Reminder timing for a trial whose end date came from the active entitlement.
public enum TrialReminder {
    public static let leadDays = 2
    /// Closer to expiry than this, no reminder can be set.
    public static let minimumLead: TimeInterval = 60

    /// The suggested reminder instant. Prefers two days before expiry, then
    /// one day before for short trials, then a short lead before expiry. Nil
    /// when the trial has already expired or is about to.
    public static func date(before expiry: Date, now: Date, calendar: Calendar = .current) -> Date? {
        guard expiry.timeIntervalSince(now) > minimumLead else { return nil }
        let candidates: [Date?] = [
            calendar.date(byAdding: .day, value: -leadDays, to: expiry),
            calendar.date(byAdding: .day, value: -1, to: expiry),
            calendar.date(byAdding: .hour, value: -1, to: expiry),
        ]
        if let preferred = candidates.compactMap({ $0 }).first(where: { $0 > now }) {
            return preferred
        }
        let fallback = now.addingTimeInterval(minimumLead)
        return fallback < expiry ? fallback : nil
    }

    /// True when the suggested reminder is exactly two calendar days before expiry.
    public static func isLeadDaysReminder(_ date: Date, expiry: Date, calendar: Calendar = .current) -> Bool {
        guard let twoDays = calendar.date(byAdding: .day, value: -leadDays, to: expiry) else { return false }
        return calendar.isDate(date, inSameDayAs: twoDays)
    }
}
