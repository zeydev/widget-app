import Foundation

/// Health metrics a widget can ask for, in display-ready form.
///
/// This is SharedStore's copy of the WidgetCore enum of the same name. The app
/// target maps between the two by `rawValue`; the duplication follows the
/// existing cross-package precedent for weather values.
public enum HealthMetric: String, Codable, Sendable, Equatable, CaseIterable {
    case steps
    case distance
    case sleep
    case heartRate
    case restingHeartRate
    case hrv
    case spo2
    case respiratoryRate
    case vo2Max
    case activeEnergy
    case basalEnergy
    case exerciseMinutes
    case standHours
    case weight
    case height
    case flightsClimbed
    case walkingSpeed
    case stepLength
    case bodyMassIndex
    case workouts
    case water
    case mindful
    case rings
}

/// Alias for App-target call sites: `SharedStore.HealthMetric` does not
/// resolve there because the `SharedStore` struct in this module shadows
/// the module name.
public typealias HealthQueryMetric = HealthMetric

/// The display-ready health values for one widget.
///
/// Units: `steps` is a count for today, `distance` is meters for today,
/// sleep fields are minutes, `heartRate`/`restingHeartRate` are bpm
/// (latest sample today), `hrv` is milliseconds (latest sample in the
/// last 7 days), `spo2` is a fraction 0...1 (latest in the last 7 days),
/// `respiratoryRate` is breaths per minute (latest in the last 7 days),
/// `vo2Max` is ml/kg/min (latest), energies are kilocalories for today,
/// `exerciseMinutes` is minutes today, `standHours` is hours today,
/// `weight` is kilograms (latest), `height` is meters (latest),
/// `flightsClimbed` is a count for today, `walkingSpeed` is m/s (latest
/// in the last 7 days), `stepLength` is meters (latest in the last 7
/// days), `bodyMassIndex` is kg/m² (latest), and
/// `latestWorkoutMinutesAgo` is minutes since the most recent workout
/// ended (any time). `waterLiters` is liters today, `mindfulMinutes` is
/// minutes today (sum of mindful session durations), and `moveGoal`
/// (kcal), `exerciseGoal` (minutes), `standGoal` (hours) are today's
/// Activity ring goals. A nil per metric means no data for that metric,
/// never zero. Fields added after v1 decode as nil from old snapshot
/// files (synthesized Codable treats missing optional keys as nil).
public struct HealthSnapshotValues: Codable, Equatable, Sendable {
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
    /// Length, active kilocalories and kind of that same workout.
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
    /// Totals per day by field name, oldest first, today last. Up to 14 days,
    /// 7 for sleep. Only metrics with at least one day of data are here.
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

    /// True when at least one display metric is present.
    public var hasAnyMetric: Bool {
        steps != nil
            || distance != nil
            || sleepMinutes != nil
            || sleepAverageMinutes != nil
            || sleepLabel != nil
            || heartRate != nil
            || restingHeartRate != nil
            || hrv != nil
            || spo2 != nil
            || respiratoryRate != nil
            || vo2Max != nil
            || activeEnergy != nil
            || basalEnergy != nil
            || exerciseMinutes != nil
            || standHours != nil
            || weight != nil
            || height != nil
            || flightsClimbed != nil
            || walkingSpeed != nil
            || stepLength != nil
            || bodyMassIndex != nil
            || latestWorkoutMinutesAgo != nil
            || deepSleepMinutes != nil
            || remSleepMinutes != nil
            || coreSleepMinutes != nil
            || awakeMinutes != nil
            || waterLiters != nil
            || mindfulMinutes != nil
            || moveGoal != nil
            || exerciseGoal != nil
            || standGoal != nil
            || daily?.isEmpty == false
    }
}

/// Whether the user has answered the HealthKit read prompt for a set of
/// types. HealthKit hides read authorization itself (a denied read just
/// returns no samples), so this is the only answer a fetcher can get.
public enum HealthReadRequestState: Sendable, Equatable {
    /// The prompt was answered (HKAuthorizationRequestStatus.unnecessary).
    case answered
    /// The prompt has not been shown for at least one type (.shouldRequest).
    case notAsked
    /// HealthKit could not say (.unknown).
    case unknown
}

/// The read gate for health fetches. Fetches never prompt: they query only
/// after the user answered the prompt, and otherwise fail as not
/// authorized. Never gate reads on `authorizationStatus(for:)`, which is
/// the write status (see docs/LESSONS.md).
public enum HealthReadGate {
    public static func mayQuery(_ state: HealthReadRequestState) -> Bool {
        state == .answered
    }
}

/// How usable a stored health snapshot is for a widget render.
public enum HealthFreshness: Equatable, Sendable {
    case none
    case fresh
    case stale
}

/// The stored envelope around `HealthSnapshotValues`: the values themselves
/// plus fetch bookkeeping, so a failed refresh can keep showing the last good
/// values as stale instead of blank.
public struct WidgetHealthSnapshot: Codable, Equatable, Sendable {
    public var values: HealthSnapshotValues?
    public var fetchedAt: Date?
    public var lastAttemptAt: Date?
    public var lastAttemptSucceeded: Bool
    public var source: String

    public init(
        values: HealthSnapshotValues?,
        fetchedAt: Date?,
        lastAttemptAt: Date?,
        lastAttemptSucceeded: Bool,
        source: String
    ) {
        self.values = values
        self.fetchedAt = fetchedAt
        self.lastAttemptAt = lastAttemptAt
        self.lastAttemptSucceeded = lastAttemptSucceeded
        self.source = source
    }

    public func freshness(at now: Date, maxAge: TimeInterval = 3600) -> HealthFreshness {
        guard let values, values.hasAnyMetric else { return .none }
        guard let fetchedAt else { return .stale }
        guard lastAttemptSucceeded else { return .stale }
        guard now.timeIntervalSince(fetchedAt) <= maxAge else { return .stale }
        return .fresh
    }

    public func recordingSuccess(
        values: HealthSnapshotValues,
        at date: Date,
        source: String
    ) -> WidgetHealthSnapshot {
        WidgetHealthSnapshot(
            values: values,
            fetchedAt: date,
            lastAttemptAt: date,
            lastAttemptSucceeded: true,
            source: source
        )
    }

    public func recordingFailure(at date: Date) -> WidgetHealthSnapshot {
        WidgetHealthSnapshot(
            values: values,
            fetchedAt: fetchedAt,
            lastAttemptAt: date,
            lastAttemptSucceeded: false,
            source: source
        )
    }

    /// The values a widget render may show at `now`, or nil when nothing may
    /// be shown. Steps and distance are "today" values: on any day after the
    /// fetch day they are dropped (sleep values stay), and a snapshot fetched
    /// more than 48 hours ago shows nothing at all. Nil when the snapshot has
    /// no values, no metric, or was never fetched.
    public func displayValues(at now: Date, calendar: Calendar) -> HealthSnapshotValues? {
        // NOTE: written with explicit returns and a single conditional
        // instead of guard + mutation. The guard/mutation form trips a
        // swift-frontend SIL verifier crash ("BorrowedFromInst verify")
        // under whole-module -O compilation on Xcode 26.6. Do not
        // "simplify" back without re-testing the archive build.
        guard let values, values.hasAnyMetric, let fetchedAt else { return nil }
        guard now.timeIntervalSince(fetchedAt) <= 48 * 3600 else { return nil }
        var copy = values
        if calendar.isDate(fetchedAt, inSameDayAs: now) {
            return copy.hasAnyMetric ? copy : nil
        }
        copy.steps = nil
        copy.distance = nil
        copy.heartRate = nil
        copy.activeEnergy = nil
        copy.basalEnergy = nil
        copy.exerciseMinutes = nil
        copy.standHours = nil
        copy.flightsClimbed = nil
        copy.waterLiters = nil
        copy.mindfulMinutes = nil
        copy.moveGoal = nil
        copy.exerciseGoal = nil
        copy.standGoal = nil
        // The last entry means today, so an older fetch would be off by a day.
        copy.daily = nil
        return copy.hasAnyMetric ? copy : nil
    }

    /// Steps and distance are "today" values, so they are only valid on the
    /// fetch day itself. False when the snapshot was never fetched.
    public func intradayIsCurrent(at now: Date, calendar: Calendar) -> Bool {
        guard let fetchedAt else { return false }
        return calendar.isDate(fetchedAt, inSameDayAs: now)
    }

    public static var empty: WidgetHealthSnapshot {
        WidgetHealthSnapshot(
            values: nil,
            fetchedAt: nil,
            lastAttemptAt: nil,
            lastAttemptSucceeded: false,
            source: "healthkit"
        )
    }
}

/// File store for per-widget health snapshots inside the App Group.
///
/// One file per widget id. A read failure is data, not an error: nil means
/// the widget draws its placeholder.
public struct HealthSnapshotStore: Sendable {
    public static let folder = "health-snapshots"

    public let directory: URL

    /// Tests and previews pass a temporary directory.
    public init(directory: URL) {
        self.directory = directory
    }

    /// Nil when the App Group is not configured.
    public init?(appGroup: String?) {
        guard let appGroup, !appGroup.isEmpty,
              let container = FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: appGroup
              )
        else { return nil }
        self.init(directory: container)
    }

    public var snapshotsDirectory: URL {
        directory.appending(path: Self.folder)
    }

    public func snapshotURL(id: String) -> URL {
        snapshotsDirectory.appending(path: "\(DesignStore.component(id))-health.json")
    }

    // MARK: Reads

    /// Nil for a missing or corrupt file.
    public func read(id: String) -> WidgetHealthSnapshot? {
        guard let data = try? Data(contentsOf: snapshotURL(id: id)) else { return nil }
        return try? Self.makeDecoder().decode(WidgetHealthSnapshot.self, from: data)
    }

    // MARK: Writes

    public func write(id: String, snapshot: WidgetHealthSnapshot) throws {
        let url = snapshotURL(id: id)
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try Self.makeEncoder().encode(snapshot).write(
                to: url,
                options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
            )
        } catch {
            throw SharedStoreError.writeFailed
        }
    }

    @discardableResult
    public func recordSuccess(
        id: String,
        values: HealthSnapshotValues,
        at date: Date,
        source: String
    ) throws -> WidgetHealthSnapshot {
        let next = (read(id: id) ?? .empty).recordingSuccess(values: values, at: date, source: source)
        try write(id: id, snapshot: next)
        return next
    }

    @discardableResult
    public func recordFailure(id: String, at date: Date) throws -> WidgetHealthSnapshot {
        let next = (read(id: id) ?? .empty).recordingFailure(at: date)
        try write(id: id, snapshot: next)
        return next
    }

    public func remove(id: String) {
        try? FileManager.default.removeItem(at: snapshotURL(id: id))
    }

    /// Deletes snapshot files whose ids are no longer kept. Mirrors
    /// `DesignStore.removeOrphans`: one file per widget, named
    /// `<component(id)>-health.json`.
    /// Deletes every health snapshot file. Used when the account is deleted:
    /// health snapshots are device-local and carry no owner envelope, so
    /// account deletion removes them all.
    public func removeAll() {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: snapshotsDirectory, includingPropertiesForKeys: nil
        )) ?? []
        for file in files where file.pathExtension == "json" {
            let stem = file.deletingPathExtension().lastPathComponent
            guard stem.hasSuffix("-health") else { continue }
            try? FileManager.default.removeItem(at: file)
        }
    }

    public func removeOrphans(keeping ids: Set<String>) {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: snapshotsDirectory, includingPropertiesForKeys: nil
        )) ?? []
        for file in files where file.pathExtension == "json" {
            let stem = file.deletingPathExtension().lastPathComponent
            guard stem.hasSuffix("-health") else { continue }
            let idPart = String(stem.dropLast(7))
            if !ids.contains(idPart) {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }

    // MARK: Internals

    private static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    private static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

/// Sleep-stage minutes for the most recent night with sleep, split by
/// stage. `asleepUnspecified` covers asleep samples with unknown stage.
public struct HealthSleepStages: Equatable, Sendable {
    public var minutes: Double
    public var averageMinutes: Double
    public var label: String?
    public var deepMinutes: Double?
    public var remMinutes: Double?
    public var coreMinutes: Double?
    public var awakeMinutes: Double?

    public init(
        minutes: Double,
        averageMinutes: Double,
        label: String?,
        deepMinutes: Double? = nil,
        remMinutes: Double? = nil,
        coreMinutes: Double? = nil,
        awakeMinutes: Double? = nil
    ) {
        self.minutes = minutes
        self.averageMinutes = averageMinutes
        self.label = label
        self.deepMinutes = deepMinutes
        self.remMinutes = remMinutes
        self.coreMinutes = coreMinutes
        self.awakeMinutes = awakeMinutes
    }
}

/// One sleep or awake sample, already converted for SharedStore. `isSleep`
/// false covers the awake and in-bed samples HealthKit reports alongside
/// asleep samples. `stageRawValue` is the raw HKCategoryValueSleepAnalysis
/// integer, or nil when the caller only knows asleep vs awake.
public struct HealthSleepSample: Sendable, Equatable {
    public var start: Date
    public var end: Date
    public var isSleep: Bool
    public var stageRawValue: Int?

    public init(start: Date, end: Date, isSleep: Bool, stageRawValue: Int? = nil) {
        self.start = start
        self.end = end
        self.isSleep = isSleep
        self.stageRawValue = stageRawValue
    }
}

/// Pure sleep summarisation over `HealthSleepSample` values. No HealthKit
/// here: the app fetches samples and converts them, this code only does the
/// calendar arithmetic, so it is testable without a device or a store.
public enum HealthSleep {
    /// The minutes and label of the most recent night with sleep, plus the
    /// mean minutes over the nights with data in the window set. Every field
    /// is nil when no night in the set has sleep.
    public struct Summary: Equatable, Sendable {
        public var minutes: Double?
        public var averageMinutes: Double?
        public var label: String?
        /// Minutes for each of the seven nights, oldest first. 0 has no data.
        public var nights: [Double]

        public init(
            minutes: Double? = nil,
            averageMinutes: Double? = nil,
            label: String? = nil,
            nights: [Double] = []
        ) {
            self.minutes = minutes
            self.averageMinutes = averageMinutes
            self.label = label
            self.nights = nights
        }
    }

    /// True when a HealthKit sleep-analysis category counts as asleep. Raw
    /// value 0 is inBed and 5 is awake; every other value counts as asleep,
    /// including the asleep stages and any unknown future value.
    // VERIFY: HKCategoryValueSleepAnalysis raw values (0 inBed, 5 awake).
    public static func classify(categoryRawValue: Int) -> Bool {
        categoryRawValue != 0 && categoryRawValue != 5
    }

    /// Stage-split summary over the seven night windows ending today:
    /// total asleep minutes plus per-stage minutes for the most recent
    /// night. Deep/REM/core come from samples whose stage raw value is
    /// known (2 asleepREM, 3 asleepCore, 4 asleepDeep — iOS 16+ stage
    /// values); awake minutes are the union of awake samples (raw 5) in
    /// that window. A stage field is nil when no sample in the window
    /// carries that stage, never zero, so a pre-stage-era night shows no
    /// fake zeros. Window and union rules match `summarize` below.
    // VERIFY: HKCategoryValueSleepAnalysis stage raw values (2 REM,
    // 3 core, 4 deep, 5 awake) on iOS 17+.
    public static func stages(
        samples: [HealthSleepSample],
        now: Date,
        calendar: Calendar
    ) -> HealthSleepStages {
        struct WindowResult {
            var day: Date
            var minutes: Double
            var deep: Double
            var rem: Double
            var core: Double
            var awake: Double
            var hasDeep: Bool
            var hasRem: Bool
            var hasCore: Bool
            var hasAwake: Bool
        }

        func noon(onDayStart dayStart: Date) -> Date {
            var components = calendar.dateComponents([.year, .month, .day], from: dayStart)
            components.hour = 12
            components.minute = 0
            components.second = 0
            components.timeZone = calendar.timeZone
            if let noon = calendar.date(from: components) {
                return noon
            }
            return calendar.date(byAdding: .hour, value: 12, to: dayStart) ?? dayStart
        }

        func unionMinutes(_ intervals: [(start: Date, end: Date)]) -> Double {
            var result = 0.0
            var mergedStart: Date?
            var mergedEnd: Date?
            let sorted = intervals.sorted { $0.start < $1.start }
            for interval in sorted {
                guard let currentStart = mergedStart, let currentEnd = mergedEnd else {
                    mergedStart = interval.start
                    mergedEnd = interval.end
                    continue
                }
                if interval.start <= currentEnd {
                    mergedEnd = max(currentEnd, interval.end)
                } else {
                    result += currentEnd.timeIntervalSince(currentStart) / 60
                    mergedStart = interval.start
                    mergedEnd = interval.end
                }
            }
            if let mergedStart, let mergedEnd {
                result += mergedEnd.timeIntervalSince(mergedStart) / 60
            }
            return result
        }

        let today = calendar.startOfDay(for: now)
        var windows: [WindowResult] = []
        windows.reserveCapacity(7)

        for offset in 0..<7 {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { continue }
            guard let previousDay = calendar.date(byAdding: .day, value: -1, to: day) else { continue }
            let windowStart = noon(onDayStart: previousDay)
            let windowEnd = noon(onDayStart: day)

            var asleep: [(start: Date, end: Date)] = []
            var deep: [(start: Date, end: Date)] = []
            var rem: [(start: Date, end: Date)] = []
            var core: [(start: Date, end: Date)] = []
            var awake: [(start: Date, end: Date)] = []
            for sample in samples where sample.end > sample.start {
                let clippedStart = max(sample.start, windowStart)
                let clippedEnd = min(sample.end, windowEnd)
                guard clippedEnd > clippedStart else { continue }
                let clipped = (start: clippedStart, end: clippedEnd)
                if sample.isSleep {
                    asleep.append(clipped)
                    switch sample.stageRawValue {
                    case 4: deep.append(clipped)
                    case 2: rem.append(clipped)
                    case 3: core.append(clipped)
                    default: break
                    }
                } else if sample.stageRawValue == 5 {
                    awake.append(clipped)
                }
            }
            windows.append(WindowResult(
                day: day,
                minutes: unionMinutes(asleep),
                deep: unionMinutes(deep),
                rem: unionMinutes(rem),
                core: unionMinutes(core),
                awake: unionMinutes(awake),
                hasDeep: !deep.isEmpty,
                hasRem: !rem.isEmpty,
                hasCore: !core.isEmpty,
                hasAwake: !awake.isEmpty
            ))
        }

        let nights = windows.filter { $0.minutes > 0 }
        guard !nights.isEmpty else {
            return HealthSleepStages(minutes: 0, averageMinutes: 0, label: nil)
        }
        let averageMinutes = nights.reduce(0.0) { $0 + $1.minutes } / Double(nights.count)
        guard let lastNight = nights.first(where: { isLastNight(endingOn: $0.day, now: now, calendar: calendar) }) else {
            return HealthSleepStages(minutes: 0, averageMinutes: averageMinutes, label: nil)
        }
        var label: String? = nil
        if let previousDay = calendar.date(byAdding: .day, value: -1, to: lastNight.day) {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "MMM d"
            formatter.timeZone = calendar.timeZone
            label = "\(formatter.string(from: previousDay)) \u{2013} \(formatter.string(from: lastNight.day))"
        }
        return HealthSleepStages(
            minutes: lastNight.minutes,
            averageMinutes: averageMinutes,
            label: label,
            deepMinutes: lastNight.hasDeep ? lastNight.deep : nil,
            remMinutes: lastNight.hasRem ? lastNight.rem : nil,
            coreMinutes: lastNight.hasCore ? lastNight.core : nil,
            awakeMinutes: lastNight.hasAwake ? lastNight.awake : nil
        )
    }

    /// Widgets call this value "last night", so an older night must not stand
    /// in for it. Before noon the night ending yesterday still counts, because
    /// the current one may not be over.
    static func isLastNight(endingOn day: Date, now: Date, calendar: Calendar) -> Bool {
        let today = calendar.startOfDay(for: now)
        if day == today { return true }
        return calendar.component(.hour, from: now) < 12
            && day == calendar.date(byAdding: .day, value: -1, to: today)
    }

    /// Summarises sleep over the seven night windows ending today and the six
    /// days before it.
    ///
    /// A night window ending on calendar day D is [D-1 12:00, D 12:00) local
    /// time. Boundaries are built with calendar day and hour components, never
    /// by adding fixed seconds to an instant, so a window spanning a DST
    /// transition still starts and ends at local noon. Minutes per window are
    /// the union of the asleep samples clipped to the window: overlapping
    /// samples merge before durations are summed, so duplicate or overlapping
    /// asleep samples never double-count. The summary reports last night only
    /// (see `isLastNight`), and the mean over every window with minutes over
    /// zero. The label names the window dates, not the samples.
    public static func summarize(
        samples: [HealthSleepSample],
        now: Date,
        calendar: Calendar
    ) -> Summary {
        struct WindowResult {
            var day: Date
            var minutes: Double
        }

        func noon(onDayStart dayStart: Date) -> Date {
            var components = calendar.dateComponents([.year, .month, .day], from: dayStart)
            components.hour = 12
            components.minute = 0
            components.second = 0
            components.timeZone = calendar.timeZone
            if let noon = calendar.date(from: components) {
                return noon
            }
            return calendar.date(byAdding: .hour, value: 12, to: dayStart) ?? dayStart
        }

        let today = calendar.startOfDay(for: now)
        var windows: [WindowResult] = []
        windows.reserveCapacity(7)

        for offset in 0..<7 {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { continue }
            guard let previousDay = calendar.date(byAdding: .day, value: -1, to: day) else { continue }
            let windowStart = noon(onDayStart: previousDay)
            let windowEnd = noon(onDayStart: day)

            var intervals: [(start: Date, end: Date)] = []
            for sample in samples where sample.isSleep && sample.end > sample.start {
                let clippedStart = max(sample.start, windowStart)
                let clippedEnd = min(sample.end, windowEnd)
                guard clippedEnd > clippedStart else { continue }
                intervals.append((start: clippedStart, end: clippedEnd))
            }
            intervals.sort { $0.start < $1.start }
            var minutes = 0.0
            var mergedStart: Date?
            var mergedEnd: Date?
            for interval in intervals {
                guard let currentStart = mergedStart, let currentEnd = mergedEnd else {
                    mergedStart = interval.start
                    mergedEnd = interval.end
                    continue
                }
                if interval.start <= currentEnd {
                    mergedEnd = max(currentEnd, interval.end)
                } else {
                    minutes += currentEnd.timeIntervalSince(currentStart) / 60
                    mergedStart = interval.start
                    mergedEnd = interval.end
                }
            }
            if let mergedStart, let mergedEnd {
                minutes += mergedEnd.timeIntervalSince(mergedStart) / 60
            }
            windows.append(WindowResult(day: day, minutes: minutes))
        }

        let nights = windows.filter { $0.minutes > 0 }
        guard !nights.isEmpty else {
            return Summary()
        }
        let perNight = Array(windows.map(\.minutes).reversed())
        let averageMinutes = nights.reduce(0.0) { $0 + $1.minutes } / Double(nights.count)
        guard let lastNight = nights.first(where: { isLastNight(endingOn: $0.day, now: now, calendar: calendar) }) else {
            return Summary(minutes: nil, averageMinutes: averageMinutes, label: nil, nights: perNight)
        }

        guard let previousDay = calendar.date(byAdding: .day, value: -1, to: lastNight.day) else {
            return Summary(
                minutes: lastNight.minutes,
                averageMinutes: averageMinutes,
                label: nil,
                nights: perNight
            )
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MMM d"
        formatter.timeZone = calendar.timeZone
        let label = "\(formatter.string(from: previousDay)) \u{2013} \(formatter.string(from: lastNight.day))"
        return Summary(
            minutes: lastNight.minutes,
            averageMinutes: averageMinutes,
            label: label,
            nights: perNight
        )
    }
}

/// Freshness and guidance text for the health section of widget detail,
/// mirroring the weather freshness phrasing in the app. Pure text over a
/// snapshot: the caller passes the lower-case metric names to offer in the
/// guidance sentence.
public enum HealthDisplayText {
    /// One-line (or two-line with guidance) freshness text. Guidance to allow
    /// Health access appears whenever there are no usable values, so the
    /// detail screen needs no extra logic.
    public static func freshnessText(
        snapshot: WidgetHealthSnapshot?,
        metricNames: [String],
        now: Date,
        accessAnswered: Bool = false
    ) -> String {
        // iOS never says that reading was refused, so once the question was
        // answered an empty result is described as what it is.
        if accessAnswered, !metricNames.isEmpty, snapshot?.values?.hasAnyMetric != true {
            return "No data for \(joinedNames(metricNames)) yet"
        }
        guard let snapshot else {
            return withGuidance("Not fetched yet", metricNames: metricNames)
        }
        switch snapshot.freshness(at: now) {
        case .fresh:
            guard let fetched = snapshot.fetchedAt else { return "Updated" }
            return "Updated \(dayTime(fetched)) \u{00B7} HealthKit"
        case .stale:
            if !snapshot.lastAttemptSucceeded, let last = snapshot.lastAttemptAt {
                return "Stale \u{00B7} last try failed \(time(last))"
            }
            if let fetched = snapshot.fetchedAt {
                return "Stale \u{00B7} updated \(dayTime(fetched))"
            }
            return "Stale"
        case .none:
            var text = "Not fetched"
            if !snapshot.lastAttemptSucceeded, let last = snapshot.lastAttemptAt {
                text = "Not fetched \u{00B7} failed \(time(last))"
            }
            if snapshot.values?.hasAnyMetric != true {
                text = withGuidance(text, metricNames: metricNames)
            }
            return text
        }
    }

    private static func withGuidance(_ text: String, metricNames: [String]) -> String {
        guard !metricNames.isEmpty else { return text }
        return "\(text)\nAllow Health access in Settings to show \(joinedNames(metricNames))."
    }

    /// "steps", "steps and sleep", "steps, distance, and sleep" (Oxford).
    private static func joinedNames(_ names: [String]) -> String {
        switch names.count {
        case 0:
            ""
        case 1:
            names[0]
        case 2:
            "\(names[0]) and \(names[1])"
        default:
            "\(names.dropLast().joined(separator: ", ")), and \(names[names.count - 1])"
        }
    }

    // Mirrors the detail screen dayTime: Today/Yesterday with the local time,
    // otherwise month and day with the local time. Patterns are pinned to
    // en_US_POSIX and the current time zone for stable copy.
    private static func dayTime(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            return "Today, \(time(date))"
        }
        if calendar.isDateInYesterday(date) {
            return "Yesterday, \(time(date))"
        }
        return "\(monthDay(date)), \(time(date))"
    }

    private static func monthDay(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = Calendar.current.isDate(date, equalTo: Date(), toGranularity: .year)
            ? "MMM d"
            : "MMM d, yyyy"
        return formatter.string(from: date)
    }

    private static func time(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "h:mm a"
        return formatter.string(from: date)
    }
}
