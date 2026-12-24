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

    /// Not loaded yet. Numbers and text draw as nothing, so a placed widget
    /// never passes the sample below off as real weather.
    public static let missing = WeatherData(
        place: "", temp: .nan, high: .nan, low: .nan, condition: "", symbol: "cloud", hourly: []
    )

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
            "temp": temp.isNaN ? .null : .number(temp),
            "high": high.isNaN ? .null : .number(high),
            "low": low.isNaN ? .null : .number(low),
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
    public var heartRate: Double?
    public var restingHeartRate: Double?
    public var hrv: Double?
    public var spo2: Double?
    public var respiratoryRate: Double?
    public var vo2Max: Double?
    public var activeEnergy: Double?
    public var basalEnergy: Double?
    public var exerciseMinutes: Double?
    public var standHours: Double?
    public var weight: Double?
    public var height: Double?
    public var flightsClimbed: Double?
    public var walkingSpeed: Double?
    public var stepLength: Double?
    public var bodyMassIndex: Double?
    public var latestWorkoutMinutesAgo: Double?
    public var latestWorkoutMinutes: Double?
    public var latestWorkoutEnergy: Double?
    public var latestWorkoutName: String?
    public var deepSleepMinutes: Double?
    public var remSleepMinutes: Double?
    public var coreSleepMinutes: Double?
    public var awakeMinutes: Double?
    public var waterLiters: Double?
    public var mindfulMinutes: Double?
    public var moveGoal: Double?
    public var exerciseGoal: Double?
    public var standGoal: Double?
    /// Totals per day by field name, oldest first, today last, up to 14.
    public var daily: [String: [Double]]?

    public init(
        steps: Double? = nil,
        distance: Double? = nil,
        sleepMinutes: Double? = nil,
        sleepAverageMinutes: Double? = nil,
        sleepLabel: String? = nil,
        heartRate: Double? = nil,
        restingHeartRate: Double? = nil,
        hrv: Double? = nil,
        spo2: Double? = nil,
        respiratoryRate: Double? = nil,
        vo2Max: Double? = nil,
        activeEnergy: Double? = nil,
        basalEnergy: Double? = nil,
        exerciseMinutes: Double? = nil,
        standHours: Double? = nil,
        weight: Double? = nil,
        height: Double? = nil,
        flightsClimbed: Double? = nil,
        walkingSpeed: Double? = nil,
        stepLength: Double? = nil,
        bodyMassIndex: Double? = nil,
        latestWorkoutMinutesAgo: Double? = nil,
        deepSleepMinutes: Double? = nil,
        remSleepMinutes: Double? = nil,
        coreSleepMinutes: Double? = nil,
        awakeMinutes: Double? = nil,
        waterLiters: Double? = nil,
        mindfulMinutes: Double? = nil,
        moveGoal: Double? = nil,
        exerciseGoal: Double? = nil,
        standGoal: Double? = nil,
        latestWorkoutMinutes: Double? = nil,
        latestWorkoutEnergy: Double? = nil,
        latestWorkoutName: String? = nil,
        daily: [String: [Double]]? = nil
    ) {
        self.steps = steps
        self.distance = distance
        self.sleepMinutes = sleepMinutes
        self.sleepAverageMinutes = sleepAverageMinutes
        self.sleepLabel = sleepLabel
        self.heartRate = heartRate
        self.restingHeartRate = restingHeartRate
        self.hrv = hrv
        self.spo2 = spo2
        self.respiratoryRate = respiratoryRate
        self.vo2Max = vo2Max
        self.activeEnergy = activeEnergy
        self.basalEnergy = basalEnergy
        self.exerciseMinutes = exerciseMinutes
        self.standHours = standHours
        self.weight = weight
        self.height = height
        self.flightsClimbed = flightsClimbed
        self.walkingSpeed = walkingSpeed
        self.stepLength = stepLength
        self.bodyMassIndex = bodyMassIndex
        self.latestWorkoutMinutesAgo = latestWorkoutMinutesAgo
        self.latestWorkoutMinutes = latestWorkoutMinutes
        self.latestWorkoutEnergy = latestWorkoutEnergy
        self.latestWorkoutName = latestWorkoutName
        self.deepSleepMinutes = deepSleepMinutes
        self.remSleepMinutes = remSleepMinutes
        self.coreSleepMinutes = coreSleepMinutes
        self.awakeMinutes = awakeMinutes
        self.waterLiters = waterLiters
        self.mindfulMinutes = mindfulMinutes
        self.moveGoal = moveGoal
        self.exerciseGoal = exerciseGoal
        self.standGoal = standGoal
        self.daily = daily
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
        if let heartRate {
            fields["heartRate"] = .number(heartRate)
        }
        if let restingHeartRate {
            fields["restingHeartRate"] = .number(restingHeartRate)
        }
        if let hrv {
            fields["hrv"] = .number(hrv)
        }
        if let spo2 {
            fields["spo2"] = .number(spo2)
        }
        if let respiratoryRate {
            fields["respiratoryRate"] = .number(respiratoryRate)
        }
        if let vo2Max {
            fields["vo2Max"] = .number(vo2Max)
        }
        if let activeEnergy {
            fields["activeEnergy"] = .number(activeEnergy)
        }
        if let basalEnergy {
            fields["basalEnergy"] = .number(basalEnergy)
        }
        if let exerciseMinutes {
            fields["exerciseMinutes"] = .number(exerciseMinutes)
        }
        if let standHours {
            fields["standHours"] = .number(standHours)
        }
        if let weight {
            fields["weight"] = .number(weight)
        }
        if let height {
            fields["height"] = .number(height)
        }
        if let flightsClimbed {
            fields["flightsClimbed"] = .number(flightsClimbed)
        }
        if let walkingSpeed {
            fields["walkingSpeed"] = .number(walkingSpeed)
        }
        if let stepLength {
            fields["stepLength"] = .number(stepLength)
        }
        if let bodyMassIndex {
            fields["bodyMassIndex"] = .number(bodyMassIndex)
        }
        if let latestWorkoutMinutesAgo {
            fields["latestWorkoutMinutesAgo"] = .number(latestWorkoutMinutesAgo)
        }
        if let latestWorkoutMinutes {
            fields["latestWorkoutMinutes"] = .number(latestWorkoutMinutes)
        }
        if let latestWorkoutEnergy {
            fields["latestWorkoutEnergy"] = .number(latestWorkoutEnergy)
        }
        if let latestWorkoutName {
            fields["latestWorkoutName"] = .string(latestWorkoutName)
        }
        if let deepSleepMinutes {
            fields["deepSleepMinutes"] = .number(deepSleepMinutes)
        }
        if let remSleepMinutes {
            fields["remSleepMinutes"] = .number(remSleepMinutes)
        }
        if let coreSleepMinutes {
            fields["coreSleepMinutes"] = .number(coreSleepMinutes)
        }
        if let awakeMinutes {
            fields["awakeMinutes"] = .number(awakeMinutes)
        }
        if let waterLiters {
            fields["waterLiters"] = .number(waterLiters)
        }
        if let mindfulMinutes {
            fields["mindfulMinutes"] = .number(mindfulMinutes)
        }
        if let moveGoal {
            fields["moveGoal"] = .number(moveGoal)
        }
        if let exerciseGoal {
            fields["exerciseGoal"] = .number(exerciseGoal)
        }
        if let standGoal {
            fields["standGoal"] = .number(standGoal)
        }
        if let daily {
            let numbers = { (days: ArraySlice<Double>) in EvalValue.array(days.map { .number($0) }) }
            fields["week"] = .object(daily.mapValues { numbers($0.suffix(7)) })
            fields["lastWeek"] = .object(daily.filter { $0.value.count >= 14 }.mapValues {
                numbers($0.dropLast(7).suffix(7))
            })
        }
        return .object(fields)
    }
}

/// The `location` root: the device's current fix, present only when the
/// design binds location and a snapshot exists. A stale fix still shows
/// (its `ageMinutes` says how old), but a widget never sees coordinates
/// from a denied permission: the namespace is absent then.
public struct LocationData: Sendable, Equatable {
    public var latitude: Double
    public var longitude: Double
    public var place: String?
    public var accuracyMeters: Double?
    public var speedMetersPerSecond: Double?
    public var altitudeMeters: Double?
    public var courseDegrees: Double?
    public var timestamp: Date

    public init(
        latitude: Double,
        longitude: Double,
        place: String? = nil,
        accuracyMeters: Double? = nil,
        speedMetersPerSecond: Double? = nil,
        altitudeMeters: Double? = nil,
        courseDegrees: Double? = nil,
        timestamp: Date
    ) {
        self.latitude = latitude
        self.longitude = longitude
        self.place = place
        self.accuracyMeters = accuracyMeters
        self.speedMetersPerSecond = speedMetersPerSecond
        self.altitudeMeters = altitudeMeters
        self.courseDegrees = courseDegrees
        self.timestamp = timestamp
    }

    /// Builds the eval object at `now` so `ageMinutes` is honest per
    /// timeline entry, not at fetch time. Speed/course/altitude omit when
    /// the fix does not carry them (a stationary fix reports speed < 0 in
    /// CoreLocation, which the fetcher maps to nil before this point).
    public func evalValue(at now: Date) -> EvalValue {
        var fields: [String: EvalValue] = [
            "latitude": .number(latitude),
            "longitude": .number(longitude),
            "timestamp": .date(timestamp),
            "ageMinutes": .number(max(0, now.timeIntervalSince(timestamp) / 60)),
        ]
        if let place {
            fields["place"] = .string(place)
        }
        if let accuracyMeters {
            fields["accuracyMeters"] = .number(accuracyMeters)
        }
        if let speedMetersPerSecond {
            fields["speedMetersPerSecond"] = .number(speedMetersPerSecond)
        }
        if let altitudeMeters {
            fields["altitudeMeters"] = .number(altitudeMeters)
        }
        if let courseDegrees {
            fields["courseDegrees"] = .number(courseDegrees)
        }
        return .object(fields)
    }
}

/// One upcoming birthday for the `contacts` root.
public struct BirthdayContextData: Sendable, Equatable {
    public var name: String
    public var nextDate: Date
    public var turningAge: Int?
    public var daysUntil: Int

    public init(name: String, nextDate: Date, turningAge: Int?, daysUntil: Int) {
        self.name = name
        self.nextDate = nextDate
        self.turningAge = turningAge
        self.daysUntil = daysUntil
    }

    public var evalValue: EvalValue {
        var fields: [String: EvalValue] = [
            "name": .string(name),
            "nextDate": .date(nextDate),
            "daysUntil": .number(Double(daysUntil)),
        ]
        if let turningAge {
            fields["turningAge"] = .number(Double(turningAge))
        }
        return .object(fields)
    }
}

/// The `contacts` root data: the upcoming-birthday list plus the
/// permission answer. Like calendar, the list is emptied at render time
/// when the status is not `ok`, so a revoked permission never leaks
/// names into a widget.
public struct ContactsContextData: Sendable, Equatable {
    public var birthdays: [BirthdayContextData]
    public var status: String

    public init(birthdays: [BirthdayContextData], status: String) {
        self.birthdays = birthdays
        self.status = status
    }
}

/// The `photos` root data: the currently featured library photo. The
/// image itself rides the normal asset pipeline (the provider
/// substitutes `assetID` for the design's placeholder ref); this struct
/// carries the facts a design can label.
public struct PhotoContextData: Sendable, Equatable {
    public var assetID: String
    public var mode: String
    public var takenAt: Date?
    public var place: String?

    public init(assetID: String, mode: String, takenAt: Date? = nil, place: String? = nil) {
        self.assetID = assetID
        self.mode = mode
        self.takenAt = takenAt
        self.place = place
    }

    public var evalValue: EvalValue {
        var fields: [String: EvalValue] = [
            "assetID": .string(assetID),
            "mode": .string(mode),
        ]
        if let takenAt {
            fields["takenAt"] = .date(takenAt)
        }
        if let place {
            fields["place"] = .string(place)
        }
        return .object(fields)
    }
}

/// The `motion` root data: coprocessor counts for today plus the
/// current classified activity.
public struct MotionContextData: Sendable, Equatable {
    public var steps: Double?
    public var floorsAscended: Double?
    public var floorsDescended: Double?
    public var distanceMeters: Double?
    public var activity: String?
    public var isStationary: Bool?

    public init(
        steps: Double? = nil,
        floorsAscended: Double? = nil,
        floorsDescended: Double? = nil,
        distanceMeters: Double? = nil,
        activity: String? = nil,
        isStationary: Bool? = nil
    ) {
        self.steps = steps
        self.floorsAscended = floorsAscended
        self.floorsDescended = floorsDescended
        self.distanceMeters = distanceMeters
        self.activity = activity
        self.isStationary = isStationary
    }

    /// Nil fields are omitted, never coerced to 0, so a missing metric
    /// evaluates to null instead of a fake zero.
    public var evalValue: EvalValue {
        var fields: [String: EvalValue] = [:]
        if let steps {
            fields["steps"] = .number(steps)
        }
        if let floorsAscended {
            fields["floorsAscended"] = .number(floorsAscended)
        }
        if let floorsDescended {
            fields["floorsDescended"] = .number(floorsDescended)
        }
        if let distanceMeters {
            fields["distanceMeters"] = .number(distanceMeters)
        }
        if let activity {
            fields["activity"] = .string(activity)
        }
        if let isStationary {
            fields["isStationary"] = .bool(isStationary)
        }
        return .object(fields)
    }
}

/// The `focus` root: whether any Focus is on, read by the app with
/// INFocusStatusCenter. `status` is `ok`, `denied`, or `unavailable`;
/// `isOn` reaches the context only when `status` is `ok`, so a denied
/// read never shows a stale value.
public struct FocusContextData: Sendable, Equatable {
    public var isOn: Bool?
    public var status: String

    public init(isOn: Bool? = nil, status: String) {
        self.isOn = isOn
        self.status = status
    }

    public var evalValue: EvalValue {
        var fields: [String: EvalValue] = ["status": .string(status)]
        if status == "ok", let isOn {
            fields["isOn"] = .bool(isOn)
        }
        return .object(fields)
    }
}

/// One song in the `music` root. `artist` and `album` are dropped from
/// the context when the library has no value, never invented.
public struct MusicItemContextData: Sendable, Equatable {
    public var title: String
    public var artist: String?
    public var album: String?

    public init(title: String, artist: String? = nil, album: String? = nil) {
        self.title = title
        self.artist = artist
        self.album = album
    }

    public var evalValue: EvalValue {
        var fields: [String: EvalValue] = ["title": .string(title)]
        if let artist, !artist.isEmpty {
            fields["artist"] = .string(artist)
        }
        if let album, !album.isEmpty {
            fields["album"] = .string(album)
        }
        return .object(fields)
    }
}

/// The `music` root: Apple Music listening read by the app with
/// MusicKit. `status` is `ok`, `denied`, or `unavailable`; `items` (at
/// most `maxItems`) and `latest` (the first item) reach the context only
/// when `status` is `ok`, so a revoked permission never shows songs.
public struct MusicContextData: Sendable, Equatable {
    public static let maxItems = 10

    public var items: [MusicItemContextData]
    public var status: String

    public init(items: [MusicItemContextData] = [], status: String) {
        self.items = items
        self.status = status
    }

    public var evalValue: EvalValue {
        var fields: [String: EvalValue] = ["status": .string(status)]
        if status == "ok" {
            let capped = Array(items.prefix(Self.maxItems))
            fields["items"] = .array(capped.map(\.evalValue))
            if let first = capped.first {
                fields["latest"] = first.evalValue
            }
        }
        return .object(fields)
    }
}

/// One accessory in the `home` root. `room` and `value` are dropped from
/// the context when absent, never invented. `value` is a short string
/// (`on`, `locked`, `open`, ...) or a number (Celsius, percent).
public struct HomeItemContextData: Sendable, Equatable {
    public var name: String
    public var room: String?
    public var kind: String
    public var value: EvalValue?

    public init(name: String, room: String? = nil, kind: String, value: EvalValue? = nil) {
        self.name = name
        self.room = room
        self.kind = kind
        self.value = value
    }

    public var evalValue: EvalValue {
        var fields: [String: EvalValue] = ["name": .string(name), "kind": .string(kind)]
        if let room, !room.isEmpty {
            fields["room"] = .string(room)
        }
        switch value {
        case .some(.string(let text)) where !text.isEmpty:
            fields["value"] = .string(text)
        case .some(.number(let number)) where number.isFinite:
            fields["value"] = .number(number)
        default:
            break
        }
        return .object(fields)
    }
}

/// The `home` root: Apple Home accessories read by the app with HomeKit
/// while it runs. `status` is `ok`, `denied`, or `unavailable`; `name`,
/// `items` (at most `maxItems`), `lightsOn` and `temperature` reach the
/// context only when `status` is `ok`. Mirrors the home block in
/// lang/context.ts.
public struct HomeContextData: Sendable, Equatable {
    public static let maxItems = 12

    public var name: String?
    public var items: [HomeItemContextData]
    public var lightsOn: Int
    public var temperature: Double?
    public var status: String

    public init(
        name: String? = nil,
        items: [HomeItemContextData] = [],
        lightsOn: Int = 0,
        temperature: Double? = nil,
        status: String
    ) {
        self.name = name
        self.items = items
        self.lightsOn = lightsOn
        self.temperature = temperature
        self.status = status
    }

    public var evalValue: EvalValue {
        var fields: [String: EvalValue] = ["status": .string(status)]
        if status == "ok" {
            if let name, !name.isEmpty {
                fields["name"] = .string(name)
            }
            fields["items"] = .array(items.prefix(Self.maxItems).map(\.evalValue))
            fields["lightsOn"] = .number(Double(max(0, lightsOn)))
            if let temperature, temperature.isFinite {
                fields["temperature"] = .number(temperature)
            }
        }
        return .object(fields)
    }
}

/// The `battery` root data: the device battery level and charging
/// state, read by the app process (UIDevice). Unlike the other
/// namespaces it needs no binding and no permission: the app reads it
/// on every refresh and every timeline entry sees the last read. The
/// widget extension cannot set `isBatteryMonitoringEnabled`, so its
/// copy is only refreshed when the app runs. `level` is a fraction
/// 0...1, nil when the level is unknown (percent -1 from UIKit).
public struct BatteryData: Sendable, Equatable {
    public var level: Double?
    public var isCharging: Bool
    public var state: String

    public init(level: Double?, isCharging: Bool, state: String) {
        self.level = level
        self.isCharging = isCharging
        self.state = state
    }

    public var evalValue: EvalValue {
        var fields: [String: EvalValue] = [
            "isCharging": .bool(isCharging),
            "state": .string(state),
        ]
        if let level {
            fields["level"] = .number(level)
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
        location: LocationData? = nil,
        contactsData: ContactsContextData? = nil,
        photosData: PhotoContextData? = nil,
        motionData: MotionContextData? = nil,
        focusData: FocusContextData? = nil,
        musicData: MusicContextData? = nil,
        homeData: HomeContextData? = nil,
        feedData: [String: JSONValue]? = nil,
        battery: BatteryData? = nil,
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
        var localCalendar = Calendar(identifier: .gregorian)
        localCalendar.timeZone = timeZone
        values["state"] = state?.current(at: now, calendar: localCalendar).evalObject ?? .object([:])
        if let targetText = design.bindings?.countdown?.target,
           let target = parseISODate(targetText, timeZone: timeZone) {
            values["countdown"] = countdownFields(
                target: target, now: now, timeZone: timeZone
            )
        }
        if let binding = design.bindings?.calendar {
            let status = calendarData?.calendarStatus ?? "unavailable"
            // Without access the namespace is empty even if the input still
            // carries events: never show data the OS no longer grants.
            let events = status == "ok" ? (calendarData?.events ?? []) : []
            let today = todayEvents(events: events, now: now, timeZone: timeZone)
            let next = nextEvent(events: events, now: now, timeZone: timeZone)
            values["calendar"] = .object([
                "events": .array(today.map(\.evalValue)),
                "upcoming": .array(
                    upcomingEvents(
                        events: events, days: binding.lookaheadDays, now: now, timeZone: timeZone
                    ).map(\.evalValue)),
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
            let metricOfField: [String: HealthMetric] = [
                "steps": .steps, "distance": .distance, "sleepMinutes": .sleep,
                "activeEnergy": .activeEnergy, "exerciseMinutes": .exerciseMinutes,
                "workouts": .workouts, "restingHeartRate": .restingHeartRate, "hrv": .hrv,
            ]
            filtered.daily = health.daily?.filter { field, _ in
                metricOfField[field].map(binding.metrics.contains) ?? false
            }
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
                filtered.deepSleepMinutes = nil
                filtered.remSleepMinutes = nil
                filtered.coreSleepMinutes = nil
                filtered.awakeMinutes = nil
            }
            if !binding.metrics.contains(.heartRate) {
                filtered.heartRate = nil
            }
            if !binding.metrics.contains(.restingHeartRate) {
                filtered.restingHeartRate = nil
            }
            if !binding.metrics.contains(.hrv) {
                filtered.hrv = nil
            }
            if !binding.metrics.contains(.spo2) {
                filtered.spo2 = nil
            }
            if !binding.metrics.contains(.respiratoryRate) {
                filtered.respiratoryRate = nil
            }
            if !binding.metrics.contains(.vo2Max) {
                filtered.vo2Max = nil
            }
            if !binding.metrics.contains(.activeEnergy) {
                filtered.activeEnergy = nil
            }
            if !binding.metrics.contains(.basalEnergy) {
                filtered.basalEnergy = nil
            }
            if !binding.metrics.contains(.exerciseMinutes) {
                filtered.exerciseMinutes = nil
            }
            if !binding.metrics.contains(.standHours) {
                filtered.standHours = nil
            }
            if !binding.metrics.contains(.weight) {
                filtered.weight = nil
            }
            if !binding.metrics.contains(.height) {
                filtered.height = nil
            }
            if !binding.metrics.contains(.flightsClimbed) {
                filtered.flightsClimbed = nil
            }
            if !binding.metrics.contains(.walkingSpeed) {
                filtered.walkingSpeed = nil
            }
            if !binding.metrics.contains(.stepLength) {
                filtered.stepLength = nil
            }
            if !binding.metrics.contains(.bodyMassIndex) {
                filtered.bodyMassIndex = nil
            }
            if !binding.metrics.contains(.workouts) {
                filtered.latestWorkoutMinutesAgo = nil
                filtered.latestWorkoutMinutes = nil
                filtered.latestWorkoutEnergy = nil
                filtered.latestWorkoutName = nil
            }
            if !binding.metrics.contains(.water) {
                filtered.waterLiters = nil
            }
            if !binding.metrics.contains(.mindful) {
                filtered.mindfulMinutes = nil
            }
            if !binding.metrics.contains(.rings) {
                filtered.moveGoal = nil
                filtered.exerciseGoal = nil
                filtered.standGoal = nil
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
            // With the location binding, sun follows the user. lat/lon are the fallback.
            let here = design.bindings?.location == nil ? nil : location
            values["sun"] = sunFields(
                lat: here?.latitude ?? sun.lat, lon: here?.longitude ?? sun.lon, now: now, timeZone: timeZone
            )
        }
        if design.bindings?.location != nil, let location {
            values["location"] = location.evalValue(at: now)
        }
        if design.bindings?.contacts != nil {
            let status = contactsData?.status ?? "unavailable"
            let birthdays = status == "ok" ? (contactsData?.birthdays ?? []) : []
            values["contacts"] = .object([
                "birthdays": .array(birthdays.map(\.evalValue)),
                "next": birthdays.first?.evalValue ?? .object([
                    "name": .null,
                    "nextDate": .null,
                    "turningAge": .null,
                    "daysUntil": .null,
                ]),
                "status": .string(status),
                "hasAccess": .bool(status == "ok"),
            ])
        }
        if design.bindings?.photos != nil, let photosData {
            values["photos"] = photosData.evalValue
        }
        if design.bindings?.motion != nil, let motionData {
            values["motion"] = motionData.evalValue
        }
        if design.bindings?.focus != nil, let focusData {
            values["focus"] = focusData.evalValue
        }
        if design.bindings?.music != nil, let musicData {
            values["music"] = musicData.evalValue
        }
        if design.bindings?.home != nil, let homeData {
            values["home"] = homeData.evalValue
        }
        if let binding = design.bindings?.feed, let feedData {
            // Only aliases the binding maps reach the context, mirroring web.
            var filtered: [String: EvalValue] = [:]
            for alias in binding.mappings.keys {
                if let value = feedData[alias] {
                    filtered[alias] = value.evalValue
                }
            }
            values["feed"] = .object(filtered)
        }
        if let battery {
            values["battery"] = battery.evalValue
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

    /// Events that have not ended yet, soonest first, capped at the 20 items
    /// a `foreach` can show. The window is `days` whole days counting today, so
    /// 7 days never shows one weekday twice. The app fetches a day more.
    static func upcomingEvents(
        events: [CalendarEventData], days: Int, now: Date, timeZone: TimeZone
    ) -> [CalendarEventData] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let last = calendar.date(
            byAdding: .day, value: days, to: calendar.startOfDay(for: now)) ?? .distantFuture
        return Array(
            events
                .filter {
                    let window = normalizedInterval(for: $0, timeZone: timeZone)
                    return window.end > now && window.start < last
                }
                .sorted { eventLess($0, $1, timeZone: timeZone) }
                .prefix(20))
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
