import Foundation

/// One JSON value from a fetched web response, in the same shape the
/// widget language evaluates. This is SharedStore's copy of the WidgetCore
/// `JSONValue` enum: SharedStore cannot import WidgetCore, and the app
/// target maps between the two case by case.
public enum WebJSONValue: Codable, Sendable, Equatable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([WebJSONValue])
    case object([String: WebJSONValue])

    // Decode recursion is bounded in practice because snapshot files are
    // app-written from ingestion-capped trees (depth <= 64 at
    // `WebJSONValue(jsonObject:)` ingestion), so no depth parameter is
    // carried in Codable.
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([WebJSONValue].self) {
            self = .array(value)
        } else if let value = try? container.decode([String: WebJSONValue].self) {
            self = .object(value)
        } else {
            throw DecodingError.dataCorruptedError(
                in: container, debugDescription: "Unsupported JSON value."
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null:
            try container.encodeNil()
        case let .bool(value):
            try container.encode(value)
        case let .number(value):
            try container.encode(value)
        case let .string(value):
            try container.encode(value)
        case let .array(value):
            try container.encode(value)
        case let .object(value):
            try container.encode(value)
        }
    }

    /// Converts one `JSONSerialization` result. Nil for anything JSON cannot
    /// have produced. The whole conversion is nil if any nested element is
    /// unsupported, so a partial tree never reads as a smaller value.
    public init?(jsonObject: Any) {
        guard let converted = WebJSONValue(jsonObject: jsonObject, depth: 0) else { return nil }
        self = converted
    }

    /// Depth-carrying conversion behind the public initializer. Arrays and
    /// objects nested beyond depth 64 fail the whole conversion, so a
    /// hostile or broken endpoint cannot hand the store an arbitrarily
    /// deep tree to encode, copy and extract from.
    init?(jsonObject: Any, depth: Int) {
        guard depth <= 64 else { return nil }
        if jsonObject is NSNull {
            self = .null
            return
        }
        if let array = jsonObject as? [Any] {
            var values: [WebJSONValue] = []
            values.reserveCapacity(array.count)
            for element in array {
                guard let converted = WebJSONValue(jsonObject: element, depth: depth + 1) else { return nil }
                values.append(converted)
            }
            self = .array(values)
            return
        }
        if let object = jsonObject as? [String: Any] {
            var fields: [String: WebJSONValue] = [:]
            for (key, value) in object {
                guard let converted = WebJSONValue(jsonObject: value, depth: depth + 1) else { return nil }
                fields[key] = converted
            }
            self = .object(fields)
            return
        }
        if let number = jsonObject as? NSNumber {
            // VERIFY: JSONSerialization represents JSON booleans as NSNumber
            // with objCType "c" on Darwin; every JSON number has another
            // objCType. Checking type with `is Bool` is unreliable after
            // bridging, so the objCType is the discriminator here.
            if String(cString: number.objCType) == "c" {
                self = .bool(number.boolValue)
            } else {
                self = .number(number.doubleValue)
            }
            return
        }
        if let string = jsonObject as? String {
            self = .string(string)
            return
        }
        return nil
    }
}

/// The extracted values for one widget: alias to the JSON value its mapping
/// path reached. A JSON null at a target is omitted by the extractor, so a
/// present field is never null at the top level; nested nulls stay.
public struct WebSnapshotValues: Codable, Equatable, Sendable {
    public var fields: [String: WebJSONValue]

    public init(fields: [String: WebJSONValue]) {
        self.fields = fields
    }

    /// True when at least one alias extracted a value.
    public var hasAnyField: Bool {
        !fields.isEmpty
    }
}

/// How usable a stored web snapshot is for a widget render.
public enum WebFreshness: Equatable, Sendable {
    case none
    case fresh
    case stale
}

/// The stored envelope around `WebSnapshotValues`: the values themselves
/// plus fetch bookkeeping, so a failed refresh can keep showing the last
/// good values as stale instead of blank.
public struct WidgetWebSnapshot: Codable, Equatable, Sendable {
    public var values: WebSnapshotValues?
    public var fetchedAt: Date?
    public var lastAttemptAt: Date?
    public var lastAttemptSucceeded: Bool
    public var source: String

    public init(
        values: WebSnapshotValues?,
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

    public func freshness(at now: Date, maxAge: TimeInterval = 3600) -> WebFreshness {
        guard let values, values.hasAnyField else { return .none }
        guard let fetchedAt else { return .stale }
        guard lastAttemptSucceeded else { return .stale }
        guard now.timeIntervalSince(fetchedAt) <= maxAge else { return .stale }
        return .fresh
    }

    public func recordingSuccess(
        values: WebSnapshotValues,
        at date: Date,
        source: String
    ) -> WidgetWebSnapshot {
        WidgetWebSnapshot(
            values: values,
            fetchedAt: date,
            lastAttemptAt: date,
            lastAttemptSucceeded: true,
            source: source
        )
    }

    public func recordingFailure(at date: Date) -> WidgetWebSnapshot {
        WidgetWebSnapshot(
            values: values,
            fetchedAt: fetchedAt,
            lastAttemptAt: date,
            lastAttemptSucceeded: false,
            source: source
        )
    }

    public static var empty: WidgetWebSnapshot {
        WidgetWebSnapshot(
            values: nil,
            fetchedAt: nil,
            lastAttemptAt: nil,
            lastAttemptSucceeded: false,
            source: "web"
        )
    }
}

/// Pure "is a fetch due" rule for one widget, for the app-side refresh
/// gate. A missing snapshot is always due. After a failed attempt the
/// widget backs off for five minutes instead of retrying on every
/// foreground. Otherwise a fetch is due once the refresh interval has
/// elapsed since the last successful fetch; with no successful fetch on
/// record it is due.
public enum WebFetchDue {
    public static func isDue(
        snapshot: WidgetWebSnapshot?, refreshMinutes: Int, now: Date
    ) -> Bool {
        guard let snapshot else { return true }
        if snapshot.lastAttemptSucceeded == false,
           let lastAttemptAt = snapshot.lastAttemptAt,
           now.timeIntervalSince(lastAttemptAt) < 300 {
            return false
        }
        guard let fetchedAt = snapshot.fetchedAt else { return true }
        return now.timeIntervalSince(fetchedAt) >= TimeInterval(refreshMinutes) * 60
    }
}

/// File store for per-widget web snapshots inside the App Group.
///
/// One file per widget id. A read failure is data, not an error: nil means
/// the widget draws its placeholder.
public struct WebSnapshotStore: Sendable {
    public static let folder = "web-snapshots"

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
        snapshotsDirectory.appending(path: "\(DesignStore.component(id))-web.json")
    }

    // MARK: Reads

    /// Nil for a missing or corrupt file.
    public func read(id: String) -> WidgetWebSnapshot? {
        guard let data = try? Data(contentsOf: snapshotURL(id: id)) else { return nil }
        return try? Self.makeDecoder().decode(WidgetWebSnapshot.self, from: data)
    }

    // MARK: Writes

    public func write(id: String, snapshot: WidgetWebSnapshot) throws {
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
        values: WebSnapshotValues,
        at date: Date,
        source: String
    ) throws -> WidgetWebSnapshot {
        let next = (read(id: id) ?? .empty).recordingSuccess(values: values, at: date, source: source)
        try write(id: id, snapshot: next)
        return next
    }

    @discardableResult
    public func recordFailure(id: String, at date: Date) throws -> WidgetWebSnapshot {
        let next = (read(id: id) ?? .empty).recordingFailure(at: date)
        try write(id: id, snapshot: next)
        return next
    }

    public func remove(id: String) {
        try? FileManager.default.removeItem(at: snapshotURL(id: id))
    }

    /// Deletes every web snapshot file. Used when the account is deleted:
    /// web snapshots are device-local and carry no owner envelope, so
    /// account deletion removes them all. Mirrors
    /// `HealthSnapshotStore.removeAll`.
    public func removeAll() {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: snapshotsDirectory, includingPropertiesForKeys: nil
        )) ?? []
        for file in files where file.pathExtension == "json" {
            let stem = file.deletingPathExtension().lastPathComponent
            guard stem.hasSuffix("-web") else { continue }
            try? FileManager.default.removeItem(at: file)
        }
    }

    /// Deletes snapshot files whose ids are no longer kept. Mirrors
    /// `WeatherSnapshotStore.removeOrphans`: one file per widget, named
    /// `<component(id)>-web.json`.
    public func removeOrphans(keeping ids: Set<String>) {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: snapshotsDirectory, includingPropertiesForKeys: nil
        )) ?? []
        for file in files where file.pathExtension == "json" {
            let stem = file.deletingPathExtension().lastPathComponent
            guard stem.hasSuffix("-web") else { continue }
            let idPart = String(stem.dropLast(4))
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

/// Freshness text for the web section of widget detail, mirroring the
/// weather and health freshness phrasing. Pure text over a snapshot.
public enum WebDisplayText {
    public static func freshnessText(
        snapshot: WidgetWebSnapshot?,
        maxAge: TimeInterval = 3600,
        now: Date
    ) -> String {
        guard let snapshot else {
            return "Not fetched yet"
        }
        switch snapshot.freshness(at: now, maxAge: maxAge) {
        case .fresh:
            guard let fetched = snapshot.fetchedAt else { return "Updated" }
            return "Updated \(dayTime(fetched, relativeTo: now))"
        case .stale:
            if !snapshot.lastAttemptSucceeded, let last = snapshot.lastAttemptAt {
                return "Stale \u{00B7} last try failed \(time(last))"
            }
            if let fetched = snapshot.fetchedAt {
                return "Stale \u{00B7} updated \(dayTime(fetched, relativeTo: now))"
            }
            return "Stale"
        case .none:
            if !snapshot.lastAttemptSucceeded, let last = snapshot.lastAttemptAt {
                return "Not fetched \u{00B7} failed \(time(last))"
            }
            return "Not fetched yet"
        }
    }

    // Mirrors the detail screen dayTime: Today/Yesterday with the local
    // time, otherwise month and day with the local time. Patterns are
    // pinned to en_US_POSIX and the current time zone for stable copy.
    // "Today" is judged against the caller-supplied `now`, not the wall
    // clock, so a snapshot rendered later in the day still reads sensibly.
    private static func dayTime(_ date: Date, relativeTo now: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDate(date, inSameDayAs: now) {
            return "Today, \(time(date))"
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: now)),
           calendar.isDate(date, inSameDayAs: yesterday) {
            return "Yesterday, \(time(date))"
        }
        return "\(monthDay(date, relativeTo: now)), \(time(date))"
    }

    private static func monthDay(_ date: Date, relativeTo now: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = Calendar.current.isDate(date, equalTo: now, toGranularity: .year)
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
