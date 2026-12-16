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

    /// Countdown fields from the remaining interval:
    /// days is whole days, hours and minutes are the remainders inside the
    /// current day and hour, totalHours is whole hours in total.
    /// Hours and minutes stay in 0 to 23 and 0 to 59 even once past, because
    /// the decomposition floors: a target 1.5 hours past reads as days -1
    /// with 22 hours and 30 minutes of remainder.
    static func countdownFields(target: Date, now: Date, timeZone: TimeZone) -> EvalValue {
        let totalSeconds = target.timeIntervalSince(now).rounded(.down)
        let daysValue = (totalSeconds / 86_400).rounded(.down)
        let remainderAfterDays = totalSeconds - daysValue * 86_400
        let hoursValue = (remainderAfterDays / 3_600).rounded(.down)
        let remainderAfterHours = remainderAfterDays - hoursValue * 3_600
        let minutesValue = (remainderAfterHours / 60).rounded(.down)
        let totalHoursValue = (totalSeconds / 3_600).rounded(.down)
        let label = formatted(target, pattern: "MMM d, yyyy", timeZone: timeZone)
        return .object([
            "days": .number(daysValue == 0 ? 0 : daysValue),
            "hours": .number(hoursValue),
            "minutes": .number(minutesValue),
            "totalHours": .number(totalHoursValue == 0 ? 0 : totalHoursValue),
            "isPast": .bool(target < now),
            "targetLabel": .string(label),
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
