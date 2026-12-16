import Foundation

// Builds the expression context for one widget timeline entry.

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
    public static func make(
        design: WidgetDesign,
        now: Date,
        timeZone: TimeZone,
        weather: WeatherData? = nil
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
        if let targetText = design.bindings?.countdown?.target,
           let target = parseISODate(targetText, timeZone: timeZone) {
            values["countdown"] = countdownFields(
                target: target, now: now, timeZone: timeZone
            )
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
