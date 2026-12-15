import Foundation

// The refresh model from docs/widget-language.md, section "Refresh model".
// WidgetKit asks for a timeline of entries; these dates fill it. Entries only
// carry a date, so a long list is cheap, but the spec caps the window anyway.

public enum DesignRefresh: Equatable, Sendable {
    case perMinute
    case hourly
}

public enum DesignTimeline {
    /// One hour of minute entries. Enough that a stale timeline is at most an
    /// hour behind even if the reload request is missed.
    public static let minuteEntryCount = 60
    /// Twelve hours of quarter-hour entries. WidgetKit spacing guidance puts
    /// entries at least about five minutes apart, and a timeline this long
    /// keeps a stale widget rare when the reload budget runs out.
    public static let slowEntryCount = 48
    public static let slowStep: TimeInterval = 900

    /// Reads the facts the model depends on from the design JSON rather than the
    /// typed model, because the widget target links WidgetCore for rendering and
    /// this store stays Foundation-only.
    ///
    /// A string search for `date.minute` can match a literal text value, which
    /// only asks WidgetKit for more entries than needed. `// ponytail:`
    ///
    /// The countdown target uses the same local-time ISO forms the language
    /// accepts. A target that does not parse leaves the hourly cadence in place.
    public static func refresh(
        designJSON: Data,
        now: Date,
        timeZone: TimeZone = .current
    ) -> DesignRefresh {
        if usesMinuteDate(designJSON) { return .perMinute }
        if let target = countdownTarget(designJSON, timeZone: timeZone) {
            let remaining = target.timeIntervalSince(now)
            if remaining > 0, remaining < 3_600 { return .perMinute }
        }
        return .hourly
    }

    /// Entry dates starting at `now`. The first entry is now so the widget has
    /// something to draw immediately.
    public static func entries(
        designJSON: Data,
        now: Date,
        timeZone: TimeZone = .current
    ) -> [DesignEntryDate] {
        switch refresh(designJSON: designJSON, now: now, timeZone: timeZone) {
        case .perMinute:
            return (0...minuteEntryCount).map {
                DesignEntryDate(date: now.addingTimeInterval(Double($0) * 60))
            }
        case .hourly:
            return (0..<slowEntryCount).map {
                DesignEntryDate(date: now.addingTimeInterval(Double($0) * slowStep))
            }
        }
    }

    /// When WidgetKit should ask for the next timeline: one step past the
    /// last entry, so a reload lands as the final entry expires instead of
    /// waiting for the system to pick a time.
    public static func reloadDate(
        designJSON: Data,
        now: Date,
        timeZone: TimeZone = .current
    ) -> Date {
        switch refresh(designJSON: designJSON, now: now, timeZone: timeZone) {
        case .perMinute:
            return now.addingTimeInterval(Double(minuteEntryCount + 1) * 60)
        case .hourly:
            return now.addingTimeInterval(Double(slowEntryCount) * slowStep)
        }
    }

    static func usesMinuteDate(_ data: Data) -> Bool {
        guard let text = String(data: data, encoding: .utf8) else { return false }
        return text.contains("date.minute")
    }

    static func countdownTarget(_ data: Data, timeZone: TimeZone) -> Date? {
        guard
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let bindings = object["bindings"] as? [String: Any],
            let countdown = bindings["countdown"] as? [String: Any],
            let target = countdown["target"] as? String
        else { return nil }
        return parseLocalDate(target, timeZone: timeZone)
    }

    static func parseLocalDate(_ text: String, timeZone: TimeZone) -> Date? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        let iso = ISO8601DateFormatter()
        if let date = iso.date(from: trimmed) { return date }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        for pattern in ["yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd"] {
            formatter.dateFormat = pattern
            if let date = formatter.date(from: trimmed) { return date }
        }
        return nil
    }
}

/// A date the widget needs an entry for. A named type keeps the widget target
/// from depending on the meaning of a bare `Date`.
public struct DesignEntryDate: Equatable, Sendable {
    public var date: Date

    public init(date: Date) {
        self.date = date
    }
}
