import Foundation
import SharedStore

// Builds the expression context for one widget timeline entry.

extension WidgetInteractionState {
    /// The `state` root: stored values plus a `<key>ChangedAt` date per
    /// changed key. Changed-at entries are written last, so they win on
    /// collision with a stored value of the same derived name.
    public var evalObject: EvalValue {
        var fields: [String: EvalValue] = [:]
        for (key, value) in values {
            switch value {
            case let .number(number): fields[key] = .number(number)
            case let .bool(flag): fields[key] = .bool(flag)
            case let .string(text): fields[key] = .string(text)
            }
        }
        for (key, date) in changedAt {
            fields["\(key)ChangedAt"] = .date(date)
        }
        return .object(fields)
    }
}

public struct HourlyWeather: Sendable, Equatable {
    public var hour: String
    public var temp: Double
    public var symbol: String

    public init(hour: String, temp: Double, symbol: String) {
        self.hour = hour
        self.temp = temp
        self.symbol = symbol
    }

    public var evalValue: EvalValue {
        .object([
            "hour": .string(hour),
            "temp": .number(temp),
            "symbol": .string(symbol),
        ])
    }
}

public struct WeatherData: Sendable, Equatable {
    public var place: String
    public var temp: Double
    public var high: Double
    public var low: Double
    public var condition: String
    public var symbol: String
    public var hourly: [HourlyWeather]

    public init(
        place: String,
        temp: Double,
        high: Double,
        low: Double,
        condition: String,
        symbol: String,
        hourly: [HourlyWeather]
    ) {
        self.place = place
        self.temp = temp
        self.high = high
        self.low = low
        self.condition = condition
        self.symbol = symbol
        self.hourly = hourly
    }

    /// Fixed sample used by dev renderers until real weather ships.
    /// The hourly list starts at the next whole hour in the context time
    /// zone and carries the temps from the spec: 21, 22, 23, 22, 20, 18.
    public static func sample(now: Date, timeZone: TimeZone) -> WeatherData {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "HH:mm"
        let temps: [Double] = [21, 22, 23, 22, 20, 18]
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let startOfHour = calendar.dateInterval(of: .hour, for: now)?.start ?? now
        let firstHour = startOfHour.addingTimeInterval(3600)
        var hourly: [HourlyWeather] = []
        for index in 0..<6 {
            let date = firstHour.addingTimeInterval(Double(index) * 3600)
            hourly.append(HourlyWeather(
                hour: formatter.string(from: date),
                temp: temps[index],
                symbol: "sun.max.fill"
            ))
        }
        return WeatherData(
            place: "Lisbon",
            temp: 21,
            high: 24,
            low: 15,
            condition: "Clear",
            symbol: "sun.max.fill",
            hourly: hourly
        )
    }

    public var evalValue: EvalValue {
        .object([
            "temp": .number(temp),
            "high": .number(high),
            "low": .number(low),
            "condition": .string(condition),
            "symbol": .string(symbol),
            "place": .string(place),
            "hourly": .array(hourly.map(\.evalValue)),
        ])
    }
}

public struct CalendarEventData: Sendable, Equatable {
    public var title: String
    public var start: Date
    public var end: Date
    public var location: String?
    public var isAllDay: Bool

    public init(title: String, start: Date, end: Date, location: String?, isAllDay: Bool) {
        self.title = title
        self.start = start
        self.end = end
        self.location = location
        self.isAllDay = isAllDay
    }

    public var evalValue: EvalValue {
        .object([
            "title": .string(title),
            "start": .date(start),
            "end": .date(end),
            "location": location.map(EvalValue.string) ?? .null,
            "isAllDay": .bool(isAllDay),
        ])
    }
}

public struct ReminderContextData: Sendable, Equatable {
    public var title: String
    public var dueDate: Date?

    public init(title: String, dueDate: Date?) {
        self.title = title
        self.dueDate = dueDate
    }

    public var evalValue: EvalValue {
        .object([
            "title": .string(title),
            "dueDate": dueDate.map(EvalValue.date) ?? .null,
        ])
    }
}

public struct CalendarContextData: Sendable, Equatable {
    public var events: [CalendarEventData]
    public var openReminders: [ReminderContextData]
    public var calendarStatus: String
    public var remindersStatus: String

    public init(
        events: [CalendarEventData],
        openReminders: [ReminderContextData],
        calendarStatus: String,
        remindersStatus: String
    ) {
        self.events = events
        self.openReminders = openReminders
        self.calendarStatus = calendarStatus
        self.remindersStatus = remindersStatus
    }
}

public struct HealthData: Sendable, Equatable {
    public var steps: Double?
    public var distance: Double?
    public var sleepMinutes: Double?
    public var sleepAverageMinutes: Double?
    public var sleepLabel: String?

    public init(
        steps: Double? = nil,
        distance: Double? = nil,
        sleepMinutes: Double? = nil,
        sleepAverageMinutes: Double? = nil,
        sleepLabel: String? = nil
    ) {
        self.steps = steps
        self.distance = distance
        self.sleepMinutes = sleepMinutes
        self.sleepAverageMinutes = sleepAverageMinutes
        self.sleepLabel = sleepLabel
    }

    /// Nil fields are omitted, never coerced to 0, so a missing metric
    /// evaluates to null instead of a fake zero.
    public var evalValue: EvalValue {
        var fields: [String: EvalValue] = [:]
        if let steps {
            fields["steps"] = .number(steps)
        }
        if let distance {
            fields["distance"] = .number(distance)
        }
        if let sleepMinutes {
            fields["sleepMinutes"] = .number(sleepMinutes)
        }
        if let sleepAverageMinutes {
            fields["sleepAverageMinutes"] = .number(sleepAverageMinutes)
        }
        if let sleepLabel {
            fields["sleepLabel"] = .string(sleepLabel)
        }
        return .object(fields)
    }
}

public struct WidgetContext: Sendable {
    public var values: [String: EvalValue]
    public var timeZone: TimeZone
    public var now: Date

    public init(values: [String: EvalValue], timeZone: TimeZone, now: Date) {
        self.values = values
        self.timeZone = timeZone
        self.now = now
    }

    /// Build the context for one timeline entry from a design.
    /// Weather defaults to the fixed Lisbon sample.
    /// Health is set only when the design binds it and a snapshot is passed.
    /// Web is set only when the design binds it and values are passed.
    public static func make(
        design: WidgetDesign,
        now: Date,
        timeZone: TimeZone,
        weather: WeatherData? = nil,
        health: HealthData? = nil,
        web: [String: JSONValue]? = nil,
        calendarData: CalendarContextData? = nil,
        state: WidgetInteractionState? = nil
    ) -> WidgetContext {
        let resolvedWeather = weather ?? WeatherData.sample(now: now, timeZone: timeZone)
        var values: [String: EvalValue] = [:]
        values["date"] = dateFields(now: now, timeZone: timeZone)
        values["weather"] = resolvedWeather.evalValue
        if let data = design.data {
            values["data"] = data.evalValue
        } else {
            values["data"] = .object([:])
        }
        values["state"] = state?.evalObject ?? .object([:])
        if let targetText = design.bindings?.countdown?.target,
           let target = parseISODate(targetText, timeZone: timeZone) {
            values["countdown"] = countdownFields(
                target: target, now: now, timeZone: timeZone
            )
        }
        if design.bindings?.calendar != nil {
            let status = calendarData?.calendarStatus ?? "unavailable"
            // Without access the namespace is empty even if the input still
            // carries events: never show data the OS no longer grants.
            let events = status == "ok" ? (calendarData?.events ?? []) : []
            let today = todayEvents(events: events, now: now, timeZone: timeZone)
            let next = nextEvent(events: events, now: now, timeZone: timeZone)
            values["calendar"] = .object([
                "events": .array(today.map(\.evalValue)),
                "next": next?.evalValue ?? .object([
                    "title": .null,
                    "start": .null,
                    "end": .null,
                    "location": .null,
                    "isAllDay": .null,
                ]),
                "todayCount": .number(Double(today.count)),
                "status": .string(status),
                "hasAccess": .bool(status == "ok"),
            ])
        }
        if design.bindings?.reminders != nil {
            let status = calendarData?.remindersStatus ?? "unavailable"
            let open = status == "ok" ? (calendarData?.openReminders ?? []) : []
            let split = remindersSplit(openReminders: open, now: now, timeZone: timeZone)
            values["reminders"] = .object([
                "openCount": .number(Double(open.count)),
                "dueTodayCount": .number(Double(split.dueToday.count)),
                "overdueCount": .number(Double(split.overdue.count)),
                "dueToday": .array(split.dueToday.map(\.evalValue)),
                "overdue": .array(split.overdue.map(\.evalValue)),
                "status": .string(status),
                "hasAccess": .bool(status == "ok"),
            ])
        }
        if let binding = design.bindings?.health, let health {
            // Only fields whose metric the binding asks for reach the
            // context: a steps-only widget never sees sleep values.
            var filtered = health
            if !binding.metrics.contains(.steps) {
                filtered.steps = nil
            }
            if !binding.metrics.contains(.distance) {
                filtered.distance = nil
            }
            if !binding.metrics.contains(.sleep) {
                filtered.sleepMinutes = nil
                filtered.sleepAverageMinutes = nil
                filtered.sleepLabel = nil
            }
            values["health"] = filtered.evalValue
        }
        if let binding = design.bindings?.web, let web {
            // Only aliases the binding maps reach the context: a snapshot
            // value the design never asked for is invisible to expressions.
            var filtered: [String: EvalValue] = [:]
            for alias in binding.mappings.keys {
                if let value = web[alias] {
                    filtered[alias] = value.evalValue
                }
            }
            values["web"] = .object(filtered)
        }
        if let sun = design.bindings?.sun {
            values["sun"] = sunFields(lat: sun.lat, lon: sun.lon, now: now, timeZone: timeZone)
        }
        return WidgetContext(values: values, timeZone: timeZone, now: now)
    }

    /// Copy with foreach bindings added.
    public func adding(item: EvalValue, index: Int) -> WidgetContext {
        var copy = values
        copy["item"] = item
        copy["index"] = .number(Double(index))
        return WidgetContext(values: copy, timeZone: timeZone, now: now)
    }

    static func dateFields(now: Date, timeZone: TimeZone) -> EvalValue {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        calendar.locale = Locale(identifier: "en_US_POSIX")
        let parts = calendar.dateComponents(
            [.year, .month, .day, .hour, .minute, .weekday], from: now
        )
        let monthName = formatted(now, pattern: "MMMM", timeZone: timeZone)
        let weekdayName = formatted(now, pattern: "EEEE", timeZone: timeZone)
        let dayOfYear = calendar.ordinality(of: .day, in: .year, for: now) ?? 0
        let weekday = parts.weekday ?? 0
        return .object([
            "now": .date(now),
            "year": .number(Double(parts.year ?? 0)),
            "month": .number(Double(parts.month ?? 0)),
            "day": .number(Double(parts.day ?? 0)),
            "weekday": .number(Double(weekday)),
            "hour": .number(Double(parts.hour ?? 0)),
            "minute": .number(Double(parts.minute ?? 0)),
            "monthName": .string(monthName),
            "weekdayName": .string(weekdayName),
            "dayOfYear": .number(Double(dayOfYear)),
            "isWeekend": .bool(weekday == 1 || weekday == 7),
        ])
    }

    /// Countdown fields for the interval from now to the target.
    /// days, hours, and minutes are the calendar decomposition in the
    /// context time zone, so a day spanning a DST transition still counts
    /// as one day even though it lasts 23 or 25 elapsed hours.
    /// totalHours is instead whole elapsed hours (the floored interval
    /// in seconds divided by 3600), so 2 calendar days over spring
    /// forward reads as 47 and over fall back as 49.
    /// For a past target the calendar components carry the negative
    /// interval back from now rather than a floored positive remainder
    /// within the previous day; isPast flags that case.
    static func countdownFields(target: Date, now: Date, timeZone: TimeZone) -> EvalValue {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        // VERIFY: past-target component signs are not asserted by tests
        // (only days/isPast/label are); future decomposition is the
        // documented dateComponents(_:from:to:) behavior.
        let parts = calendar.dateComponents([.day, .hour, .minute], from: now, to: target)
        let totalSeconds = target.timeIntervalSince(now).rounded(.down)
        let totalHoursValue = (totalSeconds / 3_600).rounded(.down)
        let label = formatted(target, pattern: "MMM d, yyyy", timeZone: timeZone)
        return .object([
            "days": .number(Double(parts.day ?? 0)),
            "hours": .number(Double(parts.hour ?? 0)),
            "minutes": .number(Double(parts.minute ?? 0)),
            "totalHours": .number(totalHoursValue == 0 ? 0 : totalHoursValue),
            "isPast": .bool(target < now),
            "targetLabel": .string(label),
        ])
    }

    /// The local day containing `now` as `[startOfDay, startOfDay + 1 day)`.
    /// The end comes from Calendar day arithmetic, never a fixed 86400
    /// seconds, so a spring-forward day is 23 hours and a fall-back day 25.
    static func localDayWindow(now: Date, timeZone: TimeZone) -> (start: Date, end: Date)? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let start = calendar.startOfDay(for: now)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return nil }
        return (start: start, end: end)
    }

    /// An all-day event occupies `[startOfDay(start), startOfDay(end))` in
    /// the context time zone, so a multi-day all-day event covers every day
    /// it spans. An end at or before the start day counts as a single day
    /// from the start. A timed event keeps its own instants.
    static func normalizedInterval(
        for event: CalendarEventData, timeZone: TimeZone
    ) -> (start: Date, end: Date) {
        guard event.isAllDay else { return (start: event.start, end: event.end) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let start = calendar.startOfDay(for: event.start)
        var end = calendar.startOfDay(for: event.end)
        if end <= start {
            end = calendar.date(byAdding: .day, value: 1, to: start) ?? event.end
        }
        return (start: start, end: end)
    }

    static func eventSortKey(
        _ event: CalendarEventData, timeZone: TimeZone
    ) -> (Date, Date, String) {
        let normalized = normalizedInterval(for: event, timeZone: timeZone)
        return (normalized.start, normalized.end, event.title)
    }

    /// Tuples support `==` but not `<`, so compare sort keys component-wise:
    /// start, then end, then title.
    static func eventLess(
        _ lhs: CalendarEventData, _ rhs: CalendarEventData, timeZone: TimeZone
    ) -> Bool {
        let a = eventSortKey(lhs, timeZone: timeZone)
        let b = eventSortKey(rhs, timeZone: timeZone)
        if a.0 != b.0 { return a.0 < b.0 }
        if a.1 != b.1 { return a.1 < b.1 }
        return a.2 < b.2
    }

    /// Events overlapping today's local day, sorted by normalized
    /// (start, end, title).
    static func todayEvents(
        events: [CalendarEventData], now: Date, timeZone: TimeZone
    ) -> [CalendarEventData] {
        guard let window = localDayWindow(now: now, timeZone: timeZone) else { return [] }
        return events
            .filter { event in
                let normalized = normalizedInterval(for: event, timeZone: timeZone)
                return normalized.start < window.end && normalized.end > window.start
            }
            .sorted {
                eventLess($0, $1, timeZone: timeZone)
            }
    }

    /// The soonest event whose normalized start is at or after `now`.
    /// Ongoing timed events have already started, so they are not next.
    static func nextEvent(
        events: [CalendarEventData], now: Date, timeZone: TimeZone
    ) -> CalendarEventData? {
        events
            .filter { normalizedInterval(for: $0, timeZone: timeZone).start >= now }
            .min {
                eventLess($0, $1, timeZone: timeZone)
            }
    }

    /// Open reminders split by their due date against today's local day.
    /// Undated and future reminders land in neither list; input order is
    /// preserved inside each list.
    static func remindersSplit(
        openReminders: [ReminderContextData], now: Date, timeZone: TimeZone
    ) -> (dueToday: [ReminderContextData], overdue: [ReminderContextData]) {
        guard let window = localDayWindow(now: now, timeZone: timeZone) else {
            return (dueToday: [], overdue: [])
        }
        var dueToday: [ReminderContextData] = []
        var overdue: [ReminderContextData] = []
        for reminder in openReminders {
            guard let dueDate = reminder.dueDate else { continue }
            if dueDate < window.start {
                overdue.append(reminder)
            } else if dueDate < window.end {
                dueToday.append(reminder)
            }
        }
        return (dueToday: dueToday, overdue: overdue)
    }

    /// Sunrise/sunset for the bound place via the NOAA solar calculator,
    /// mirroring lang/context.ts. lat/lon in degrees; result instants are
    /// absolute (minutes from UTC midnight of the local calendar date).
    static func sunFields(lat: Double, lon: Double, now: Date, timeZone: TimeZone) -> EvalValue {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        calendar.locale = Locale(identifier: "en_US_POSIX")
        let parts = calendar.dateComponents([.year, .month, .day, .hour], from: now)
        let year = parts.year ?? 0
        let month = parts.month ?? 0
        let day = parts.day ?? 0
        let hour = parts.hour ?? 0
        let dayOfYear = calendar.ordinality(of: .day, in: .year, for: now) ?? 0
        let gamma = (2 * Double.pi / 365) * (Double(dayOfYear) - 1 + (Double(hour) - 12) / 24)
        let eqtime = 229.18 * (0.000075 + 0.001868 * cos(gamma) - 0.032077 * sin(gamma) - 0.014615 * cos(2 * gamma) - 0.040849 * sin(2 * gamma))
        let decl = 0.006918 - 0.399912 * cos(gamma) + 0.070257 * sin(gamma) - 0.006758 * cos(2 * gamma) + 0.000907 * sin(2 * gamma) - 0.002697 * cos(3 * gamma) + 0.00148 * sin(3 * gamma)
        let latRad = lat * Double.pi / 180
        let cosHA = cos(90.833 * Double.pi / 180) / (cos(latRad) * cos(decl)) - tan(latRad) * tan(decl)
        let haDeg = acos(min(1, max(-1, cosHA))) * 180 / Double.pi
        let solarNoonMin = 720 - 4 * lon - eqtime
        var utcCalendar = Calendar(identifier: .gregorian)
        utcCalendar.timeZone = TimeZone(secondsFromGMT: 0) ?? timeZone
        let baseComponents = DateComponents(year: year, month: month, day: day)
        let base = utcCalendar.date(from: baseComponents) ?? now
        let sunrise = base.addingTimeInterval((solarNoonMin - 4 * haDeg) * 60)
        let sunset = base.addingTimeInterval((solarNoonMin + 4 * haDeg) * 60)
        let span = sunset.timeIntervalSince(sunrise)
        let progress = span > 0 ? min(1, max(0, now.timeIntervalSince(sunrise) / span)) : 0
        return .object([
            "sunrise": .date(sunrise),
            "sunset": .date(sunset),
            "sunriseLabel": .string(formatted(sunrise, pattern: "h:mm a", timeZone: timeZone)),
            "sunsetLabel": .string(formatted(sunset, pattern: "h:mm a", timeZone: timeZone)),
            "isDay": .bool(now >= sunrise && now <= sunset),
            "progress": .number(progress),
            "sunsetInMinutes": .number(Double(Int(sunset.timeIntervalSince(now) / 60))),
            "sunriseInMinutes": .number(Double(Int(sunrise.timeIntervalSince(now) / 60))),
            "dayLengthMinutes": .number(Double(Int(span / 60))),
        ])
    }

    static func formatted(_ date: Date, pattern: String, timeZone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }
}
