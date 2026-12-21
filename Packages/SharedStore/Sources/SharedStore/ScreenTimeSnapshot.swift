import Foundation

/// The `screenTime.status` strings, shared by the app, the monitor
/// extension and tests. Same vocabulary as focus and music.
public enum ScreenTimeStatusValue {
    public static let ok = "ok"
    public static let denied = "denied"
    public static let unavailable = "unavailable"

    /// The status the app records: `denied` when access is denied, `ok`
    /// only when access is approved, apps are picked and monitoring
    /// started, `unavailable` otherwise (not asked, nothing picked, or the
    /// schedule failed to start).
    public static func resolve(approved: Bool, denied: Bool, hasSelection: Bool, monitoring: Bool) -> String {
        if denied { return Self.denied }
        if approved, hasSelection, monitoring { return ok }
        return unavailable
    }
}

/// Schedule math for the Screen Time estimate. Apple's
/// DeviceActivityReport cannot send data out of its sandbox, so the app
/// monitors a daily schedule with one threshold event every `stepMinutes`
/// up to `capMinutes`, and the DeviceActivityMonitor extension records the
/// highest threshold reached. The estimate is a lower bound in
/// `stepMinutes` steps. Foundation-only so the app, the extension and
/// tests share it.
public enum ScreenTimeSchedule {
    public static let stepMinutes = 5
    // VERIFY: Apple documents no maximum number of events per
    // DeviceActivityCenter.startMonitoring call. 144 events (5 minutes up
    // to 12 hours) is assumed to be accepted; if startMonitoring throws or
    // the extension misses events, lower the cap or widen the step.
    public static let capMinutes = 720
    /// The DeviceActivityName raw value the app starts and the extension
    /// matches.
    public static let activityName = "sill.screenTime.daily"
    public static let eventPrefix = "sill.screenTime.min."

    /// Threshold minutes `step, 2*step, ...` up to and including `cap`.
    /// Empty for a non-positive step or a cap below one step.
    public static func thresholdMinutes(step: Int = stepMinutes, cap: Int = capMinutes) -> [Int] {
        guard step > 0, cap >= step else { return [] }
        return Array(stride(from: step, through: cap, by: step))
    }

    /// The DeviceActivityEvent.Name raw value for a threshold.
    public static func eventName(minutes: Int) -> String {
        "\(eventPrefix)\(minutes)"
    }

    /// The threshold minutes an event name carries, nil for a foreign or
    /// malformed name.
    public static func minutes(fromEventName name: String) -> Int? {
        guard name.hasPrefix(eventPrefix),
              let minutes = Int(name.dropFirst(eventPrefix.count)),
              minutes > 0
        else { return nil }
        return minutes
    }

    /// `yyyy-MM-dd` in the given calendar's time zone. Lexicographic
    /// order matches day order, which `ScreenTimeUsage` relies on.
    public static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}

/// The extension-written usage: the highest threshold reached on `day`.
public struct ScreenTimeUsage: Codable, Equatable, Sendable {
    public var day: String
    public var minutes: Int
    public var updatedAt: Date?

    public init(day: String, minutes: Int, updatedAt: Date? = nil) {
        self.day = day
        self.minutes = minutes
        self.updatedAt = updatedAt
    }

    /// Merge a reached threshold into the stored usage. The same day keeps
    /// the larger value (events can arrive out of order), a newer day
    /// replaces the stored one, and an event for an older day is ignored.
    public static func merge(
        _ current: ScreenTimeUsage?,
        reached minutes: Int,
        day: String,
        at date: Date
    ) -> ScreenTimeUsage {
        let reached = max(0, minutes)
        guard let current else {
            return ScreenTimeUsage(day: day, minutes: reached, updatedAt: date)
        }
        if day > current.day {
            return ScreenTimeUsage(day: day, minutes: reached, updatedAt: date)
        }
        if day < current.day || reached <= current.minutes {
            return current
        }
        return ScreenTimeUsage(day: day, minutes: reached, updatedAt: date)
    }

    /// Day rollover for `intervalDidStart`: a stored value for an earlier
    /// day becomes 0 for `day`; the same day keeps its value, because the
    /// interval start can arrive after the first threshold of the day.
    public static func rollover(_ current: ScreenTimeUsage?, day: String, at date: Date) -> ScreenTimeUsage {
        if let current, current.day >= day {
            return current
        }
        return ScreenTimeUsage(day: day, minutes: 0, updatedAt: date)
    }

    /// The minutes to show on `today`: 0 for a stale day.
    public func minutes(on today: String) -> Int {
        day == today ? max(0, minutes) : 0
    }
}

/// The app-written settings: authorization status at the last app read,
/// and the user's label for the picked apps.
public struct ScreenTimeSettings: Codable, Equatable, Sendable {
    public var status: String
    public var label: String?
    public var updatedAt: Date?

    public init(status: String, label: String? = nil, updatedAt: Date? = nil) {
        self.status = status
        self.label = label
        self.updatedAt = updatedAt
    }
}

/// What the widget shows: mirrors WidgetCore's ScreenTimeContextData.
public struct ScreenTimeDisplay: Equatable, Sendable {
    public var minutes: Int?
    public var label: String?
    public var status: String

    public init(minutes: Int?, label: String?, status: String) {
        self.minutes = minutes
        self.label = label
        self.status = status
    }

    /// Nil without settings (the app never set Screen Time up), so the
    /// widget's namespace stays absent. Minutes only when `ok`, 0 when the
    /// stored usage is from an earlier day or missing.
    public static func make(
        settings: ScreenTimeSettings?,
        usage: ScreenTimeUsage?,
        today: String
    ) -> ScreenTimeDisplay? {
        guard let settings else { return nil }
        let label = settings.label.flatMap { $0.isEmpty ? nil : $0 }
        guard settings.status == ScreenTimeStatusValue.ok else {
            return ScreenTimeDisplay(minutes: nil, label: label, status: settings.status)
        }
        return ScreenTimeDisplay(
            minutes: usage?.minutes(on: today) ?? 0,
            label: label,
            status: ScreenTimeStatusValue.ok
        )
    }
}

/// File store for the device-global Screen Time snapshot inside the App
/// Group. Screen Time is one selection per device (not per widget): the
/// app writes the settings and the opaque FamilyActivitySelection data,
/// the monitor extension writes the usage. A read failure is data: nil.
public struct ScreenTimeSnapshotStore: Sendable {
    public static let folder = "screen-time"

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

    var usageURL: URL { snapshotsDirectory.appending(path: "usage.json") }
    var settingsURL: URL { snapshotsDirectory.appending(path: "settings.json") }
    var selectionURL: URL { snapshotsDirectory.appending(path: "selection.json") }

    // MARK: Usage (monitor extension)

    public func readUsage() -> ScreenTimeUsage? {
        read(ScreenTimeUsage.self, at: usageURL)
    }

    @discardableResult
    public func recordThreshold(
        minutes: Int,
        at date: Date,
        calendar: Calendar = .current
    ) throws -> ScreenTimeUsage {
        let day = ScreenTimeSchedule.dayKey(for: date, calendar: calendar)
        let current = readUsage()
        let next = ScreenTimeUsage.merge(current, reached: minutes, day: day, at: date)
        if next != current {
            try write(next, to: usageURL)
        }
        return next
    }

    @discardableResult
    public func rolloverDay(at date: Date, calendar: Calendar = .current) throws -> ScreenTimeUsage {
        let day = ScreenTimeSchedule.dayKey(for: date, calendar: calendar)
        let current = readUsage()
        let next = ScreenTimeUsage.rollover(current, day: day, at: date)
        if next != current {
            try write(next, to: usageURL)
        }
        return next
    }

    /// Forces today's usage to 0. The app calls it when the selection
    /// changes, so a smaller selection does not keep the old maximum.
    public func resetUsage(at date: Date, calendar: Calendar = .current) throws {
        let day = ScreenTimeSchedule.dayKey(for: date, calendar: calendar)
        try write(ScreenTimeUsage(day: day, minutes: 0, updatedAt: date), to: usageURL)
    }

    // MARK: Settings and selection (app)

    public func readSettings() -> ScreenTimeSettings? {
        read(ScreenTimeSettings.self, at: settingsURL)
    }

    public func writeSettings(_ settings: ScreenTimeSettings) throws {
        try write(settings, to: settingsURL)
    }

    /// The encoded FamilyActivitySelection, opaque to SharedStore.
    public func readSelectionData() -> Data? {
        try? Data(contentsOf: selectionURL)
    }

    public func writeSelectionData(_ data: Data) throws {
        try writeData(data, to: selectionURL)
    }

    // MARK: Widget

    public func display(now: Date, calendar: Calendar = .current) -> ScreenTimeDisplay? {
        ScreenTimeDisplay.make(
            settings: readSettings(),
            usage: readUsage(),
            today: ScreenTimeSchedule.dayKey(for: now, calendar: calendar)
        )
    }

    /// Deletes every Screen Time file. Used on account deletion: the
    /// snapshot is device-local and carries no owner envelope.
    public func removeAll() {
        try? FileManager.default.removeItem(at: snapshotsDirectory)
    }

    // MARK: Internals

    private func read<T: Decodable>(_ type: T.Type, at url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(type, from: data)
    }

    private func write<T: Encodable>(_ value: T, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(value) else { throw SharedStoreError.writeFailed }
        try writeData(data, to: url)
    }

    private func writeData(_ data: Data, to url: URL) throws {
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try data.write(
                to: url,
                options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
            )
        } catch {
            throw SharedStoreError.writeFailed
        }
    }
}
