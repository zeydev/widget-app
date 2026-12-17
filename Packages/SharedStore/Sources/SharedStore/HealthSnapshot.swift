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
}

/// Alias for App-target call sites: `SharedStore.HealthMetric` does not
/// resolve there because the `SharedStore` struct in this module shadows
/// the module name.
public typealias HealthQueryMetric = HealthMetric

/// The display-ready health values for one widget.
///
/// Units: `steps` is a count for today, `distance` is meters for today, and
/// the sleep fields are minutes. A nil per metric means no data for that
/// metric, never zero.
public struct HealthSnapshotValues: Codable, Equatable, Sendable {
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

    /// True when at least one display metric is present.
    public var hasAnyMetric: Bool {
        steps != nil
            || distance != nil
            || sleepMinutes != nil
            || sleepAverageMinutes != nil
            || sleepLabel != nil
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

/// One sleep or awake sample, already converted for SharedStore. `isSleep`
/// false covers the awake and in-bed samples HealthKit reports alongside
/// asleep samples.
public struct HealthSleepSample: Sendable, Equatable {
    public var start: Date
    public var end: Date
    public var isSleep: Bool

    public init(start: Date, end: Date, isSleep: Bool) {
        self.start = start
        self.end = end
        self.isSleep = isSleep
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

        public init(
            minutes: Double? = nil,
            averageMinutes: Double? = nil,
            label: String? = nil
        ) {
            self.minutes = minutes
            self.averageMinutes = averageMinutes
            self.label = label
        }
    }

    /// True when a HealthKit sleep-analysis category counts as asleep. Raw
    /// value 0 is inBed and 5 is awake; every other value counts as asleep,
    /// including the asleep stages and any unknown future value.
    // VERIFY: HKCategoryValueSleepAnalysis raw values (0 inBed, 5 awake).
    public static func classify(categoryRawValue: Int) -> Bool {
        categoryRawValue != 0 && categoryRawValue != 5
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
    /// asleep samples never double-count. The summary reports the most recent
    /// window with minutes over zero, and the mean over every window with
    /// minutes over zero. The label names the window dates, not the samples.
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
        guard let lastNight = nights.first else {
            return Summary()
        }
        let averageMinutes = nights.reduce(0.0) { $0 + $1.minutes } / Double(nights.count)

        guard let previousDay = calendar.date(byAdding: .day, value: -1, to: lastNight.day) else {
            return Summary(
                minutes: lastNight.minutes,
                averageMinutes: averageMinutes,
                label: nil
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
            label: label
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
        now: Date
    ) -> String {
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
