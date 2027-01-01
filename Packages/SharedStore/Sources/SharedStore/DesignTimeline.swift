import Foundation

// The refresh model from docs/widget-language.md, section "Refresh model".
// WidgetKit asks for a timeline of entries; these dates fill it. Entries only
// carry a date, so a long list is cheap, but the spec caps the window anyway.

public enum DesignRefresh: Equatable, Sendable {
    case perMinute
    case hourly
    case web(interval: TimeInterval)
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
    /// A web binding asks for its own refresh interval (fifteen minutes or
    /// more; a smaller raw value leaves the hourly cadence in place); the
    /// per-minute checks above keep precedence over it.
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
        if let interval = webRefreshInterval(designJSON) {
            return .web(interval: interval)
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
            return clockEntries(count: minuteEntryCount + 1, step: 60, now: now)
        case .hourly:
            return clockEntries(count: slowEntryCount, step: slowStep, now: now)
        case let .web(interval):
            let count = webEntryCount(step: interval)
            return (0..<count).map {
                DesignEntryDate(date: now.addingTimeInterval(Double($0) * interval))
            }
        }
    }

    /// The first entry is now and the rest land on the clock, so a minute
    /// changes on the minute and a date changes at midnight. Every time zone is
    /// a whole number of quarter hours from UTC.
    static func clockEntries(count: Int, step: TimeInterval, now: Date) -> [DesignEntryDate] {
        let start = (now.timeIntervalSince1970 / step).rounded(.down) * step
        return (0..<count).map {
            DesignEntryDate(date: $0 == 0 ? now : Date(timeIntervalSince1970: start + Double($0) * step))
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
        case let .web(interval):
            return now.addingTimeInterval(interval * Double(webEntryCount(step: interval)))
        }
    }

    static func usesMinuteDate(_ data: Data) -> Bool {
        guard let text = String(data: data, encoding: .utf8) else { return false }
        if text.contains("date.minute") || text.contains("minutesUntil(") { return true }
        guard text.contains("dateFormat") || text.contains("\"pen\""),
              let design = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return false }
        let pen = design["pen"] as? [String: Any]
        if let code = pen?["code"] as? [String: String], code.values.contains(where: readsClock) { return true }
        return containsMinuteClock(design["layouts"] ?? "") || containsMinuteClock(pen?["inputs"] ?? "")
    }

    /// Drawing code that asks for the time itself, for a clock or a countdown.
    private static func readsClock(_ code: String) -> Bool {
        code.range(of: #"\bnew\s+Date\s*\(\s*\)|\bDate\s*\.\s*now\b"#, options: .regularExpression) != nil
    }

    // World clocks format date.now directly, including inside a hand's rotation.
    // Match the hour or minute in that call's pattern only; months are a capital M. A fixed event time or a weekday
    // next to one should keep the slower cadence.
    private static func containsMinuteClock(_ value: Any) -> Bool {
        if let text = value as? String {
            guard text.contains("dateFormat") else { return false }
            return text.range(
                of: #"\bdateFormat\s*\(\s*date\s*\.\s*now\s*,\s*["'][^"']*[hHm]"#,
                options: .regularExpression
            ) != nil
        }
        if let fields = value as? [String: Any] {
            return fields.values.contains(where: containsMinuteClock)
        }
        if let items = value as? [Any] {
            return items.contains(where: containsMinuteClock)
        }
        return false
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

    /// The web binding's refresh interval in seconds. Raw design JSON can
    /// carry a smaller number than the decoder would accept, so a value
    /// below the 15-minute floor the binding rules enforce leaves the
    /// hourly cadence in place rather than pretending a clamped interval
    /// was asked for. A missing or non-integer value does the same.
    static func webRefreshInterval(_ data: Data) -> TimeInterval? {
        guard
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let bindings = object["bindings"] as? [String: Any],
            let web = bindings["web"] as? [String: Any],
            let raw = web["refreshMinutes"],
            let number = raw as? NSNumber,
            String(cString: number.objCType) != "c"
        else { return nil }
        let minutes = number.doubleValue
        guard minutes.isFinite, minutes == minutes.rounded(.towardZero), minutes >= 15 else { return nil }
        return minutes * 60
    }

    /// Entries for a web interval: as many steps as fit in twelve hours,
    /// capped at the slow entry count, at least one.
    static func webEntryCount(step: TimeInterval) -> Int {
        guard step.isFinite, step > 0 else { return 1 }
        return max(1, min(slowEntryCount, Int(43_200 / step)))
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
