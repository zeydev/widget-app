import Foundation

// MARK: - Values

/// An accessory's display value: a short string (`on`, `locked`, `open`)
/// or a number (Celsius, percent). Encoded as a bare JSON string or
/// number.
public enum HomeItemValue: Codable, Equatable, Sendable {
    case text(String)
    case number(Double)

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let number = try? container.decode(Double.self) {
            self = .number(number)
        } else {
            self = .text(try container.decode(String.self))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .text(let text): try container.encode(text)
        case .number(let number): try container.encode(number)
        }
    }
}

/// One accessory in a home snapshot. `room` and `value` stay nil when
/// HomeKit has none; they are never invented.
public struct HomeSnapshotItem: Codable, Equatable, Sendable {
    public var name: String
    public var room: String?
    public var kind: String
    public var value: HomeItemValue?

    public init(name: String, room: String? = nil, kind: String, value: HomeItemValue? = nil) {
        self.name = name
        self.room = room
        self.kind = kind
        self.value = value
    }
}

/// The display-ready Apple Home values, shared by every widget that binds
/// `home` (HomeKit has one set of homes per user, so there is one
/// snapshot, not one per widget). `status` is `ok`, `denied`, or
/// `unavailable` (see `HomeStatusValue`). `name`, `items`, `lightsOn` and
/// `temperature` are only meaningful when `status` is `ok`.
public struct HomeSnapshotValues: Codable, Equatable, Sendable {
    public static let maxItems = 12

    public var name: String?
    public var items: [HomeSnapshotItem]
    public var lightsOn: Int
    public var temperature: Double?
    public var status: String

    public init(
        name: String? = nil,
        items: [HomeSnapshotItem] = [],
        lightsOn: Int = 0,
        temperature: Double? = nil,
        status: String
    ) {
        self.name = name
        self.items = Array(items.prefix(Self.maxItems))
        self.lightsOn = lightsOn
        self.temperature = temperature
        self.status = status
    }

    /// The items to render: at most `maxItems`, and none unless the read
    /// succeeded.
    public var displayItems: [HomeSnapshotItem] {
        status == HomeStatusValue.ok ? Array(items.prefix(Self.maxItems)) : []
    }
}

/// The `home.status` strings, shared by the app fetcher and tests.
public enum HomeStatusValue {
    public static let ok = "ok"
    public static let denied = "denied"
    public static let unavailable = "unavailable"
}

/// The `home.items[].kind` strings.
public enum HomeKind {
    public static let light = "light"
    public static let temperature = "temperature"
    public static let humidity = "humidity"
    public static let lock = "lock"
    public static let door = "door"
    public static let outlet = "outlet"
    public static let other = "other"
}

// MARK: - Mapping (HomeKit free)

/// The accessory category, mapped by the app from
/// `HMAccessoryCategoryType*` so this file stays HomeKit free.
public enum HomeAccessoryCategory: String, Sendable, Equatable {
    case lightbulb
    case outlet
    case switchDevice
    case doorLock
    case door
    case garageDoor
    case window
    case sensor
    case thermostat
    case other
}

/// The characteristic a reading came from, mapped by the app from
/// `HMCharacteristicType*`. Values use HomeKit's raw numbers: power is
/// 0 or 1, temperature is Celsius, humidity is percent, lock state is
/// 0 unsecured, 1 secured, 2 jammed, 3 unknown; contact state is 0
/// contact detected (closed), 1 not detected (open); door state is 0
/// open, 1 closed, 2 opening, 3 closing, 4 stopped; position is 0 to 100.
public enum HomeReadingType: String, Sendable, Equatable {
    case power
    case temperature
    case humidity
    case lockState
    case contactState
    case doorState
    case position
}

public struct HomeReading: Sendable, Equatable {
    public var type: HomeReadingType
    public var value: Double

    public init(type: HomeReadingType, value: Double) {
        self.type = type
        self.value = value
    }
}

/// One accessory as plain values, built by the app from `HMAccessory`.
public struct HomeAccessoryInput: Sendable, Equatable {
    public var name: String
    public var room: String?
    public var category: HomeAccessoryCategory
    public var readings: [HomeReading]

    public init(name: String, room: String? = nil, category: HomeAccessoryCategory, readings: [HomeReading] = []) {
        self.name = name
        self.room = room
        self.category = category
        self.readings = readings
    }
}

/// Turns plain accessory readings into the snapshot values. Pure, so the
/// kind, value, cap, `lightsOn` and `temperature` rules are testable
/// without HomeKit.
public enum HomeMapper {
    /// The kind for an accessory: its category first, then (for sensors
    /// and uncategorized accessories) the first matching reading.
    public static func kind(for accessory: HomeAccessoryInput) -> String {
        switch accessory.category {
        case .lightbulb: return HomeKind.light
        case .outlet, .switchDevice: return HomeKind.outlet
        case .doorLock: return HomeKind.lock
        case .door, .garageDoor, .window: return HomeKind.door
        case .thermostat: return HomeKind.temperature
        case .sensor, .other:
            let types = Set(accessory.readings.map(\.type))
            if types.contains(.temperature) { return HomeKind.temperature }
            if types.contains(.humidity) { return HomeKind.humidity }
            if types.contains(.contactState) || types.contains(.doorState) { return HomeKind.door }
            if types.contains(.lockState) { return HomeKind.lock }
            return HomeKind.other
        }
    }

    /// The display value for an accessory of `kind`, or nil when the
    /// needed reading is missing or unknown.
    public static func value(for accessory: HomeAccessoryInput, kind: String) -> HomeItemValue? {
        func reading(_ type: HomeReadingType) -> Double? {
            accessory.readings.first { $0.type == type && $0.value.isFinite }?.value
        }
        // HomeKit state codes are small integers; anything else is unknown.
        func code(_ type: HomeReadingType) -> Int? {
            guard let raw = reading(type), raw >= 0, raw < 100 else { return nil }
            return Int(raw)
        }
        switch kind {
        case HomeKind.light, HomeKind.outlet, HomeKind.other:
            guard let power = reading(.power) else { return nil }
            return .text(power != 0 ? "on" : "off")
        case HomeKind.temperature:
            guard let celsius = reading(.temperature) else { return nil }
            return .number((celsius * 10).rounded() / 10)
        case HomeKind.humidity:
            guard let percent = reading(.humidity) else { return nil }
            return .number(min(100, max(0, percent.rounded())))
        case HomeKind.lock:
            switch code(.lockState) {
            case 0: return .text("unlocked")
            case 1: return .text("locked")
            case 2: return .text("jammed")
            default: return nil
            }
        case HomeKind.door:
            if let state = code(.doorState) {
                switch state {
                case 0: return .text("open")
                case 1: return .text("closed")
                case 2: return .text("opening")
                case 3: return .text("closing")
                case 4: return .text("stopped")
                default: return nil
                }
            }
            if let position = reading(.position) {
                return .text(position > 0 ? "open" : "closed")
            }
            if let contact = reading(.contactState) {
                return .text(contact == 0 ? "closed" : "open")
            }
            return nil
        default:
            return nil
        }
    }

    public static func item(for accessory: HomeAccessoryInput) -> HomeSnapshotItem {
        let kind = Self.kind(for: accessory)
        let room = accessory.room.flatMap { $0.isEmpty ? nil : $0 }
        return HomeSnapshotItem(name: accessory.name, room: room, kind: kind, value: Self.value(for: accessory, kind: kind))
    }

    /// The `ok` values for a home. Known kinds come first (in input
    /// order), `other` last, then the list is capped at `maxItems`.
    /// `lightsOn` and `temperature` look at every accessory, not only
    /// the capped list.
    public static func values(homeName: String?, accessories: [HomeAccessoryInput]) -> HomeSnapshotValues {
        let all = accessories.map { Self.item(for: $0) }
        let known = all.filter { $0.kind != HomeKind.other }
        let others = all.filter { $0.kind == HomeKind.other }
        let lightsOn = all.filter { $0.kind == HomeKind.light && $0.value == HomeItemValue.text("on") }.count
        let temperature = all.lazy.compactMap { item -> Double? in
            guard item.kind == HomeKind.temperature, case .number(let celsius)? = item.value else { return nil }
            return celsius
        }.first
        let name = homeName.flatMap { $0.isEmpty ? nil : $0 }
        return HomeSnapshotValues(
            name: name,
            items: known + others,
            lightsOn: lightsOn,
            temperature: temperature,
            status: HomeStatusValue.ok
        )
    }
}

// MARK: - Snapshot envelope and store

/// How usable a stored home snapshot is for a widget render.
public enum HomeFreshness: Equatable, Sendable {
    case none
    case fresh
    case stale
}

/// The stored envelope around `HomeSnapshotValues`: the values plus
/// fetch bookkeeping, so a failed read keeps showing the last good
/// values as stale instead of blank. `fetchedAt` is when the values were
/// read (the last app open that reached HomeKit).
public struct WidgetHomeSnapshot: Codable, Equatable, Sendable {
    public var values: HomeSnapshotValues?
    public var fetchedAt: Date?
    public var lastAttemptAt: Date?
    public var lastAttemptSucceeded: Bool
    public var source: String

    public init(
        values: HomeSnapshotValues?,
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

    public func freshness(at now: Date, maxAge: TimeInterval = 3600) -> HomeFreshness {
        guard values != nil else { return .none }
        guard let fetchedAt else { return .stale }
        guard lastAttemptSucceeded else { return .stale }
        guard now.timeIntervalSince(fetchedAt) <= maxAge else { return .stale }
        return .fresh
    }

    public func recordingSuccess(values: HomeSnapshotValues, at date: Date, source: String) -> WidgetHomeSnapshot {
        WidgetHomeSnapshot(values: values, fetchedAt: date, lastAttemptAt: date, lastAttemptSucceeded: true, source: source)
    }

    public func recordingFailure(at date: Date) -> WidgetHomeSnapshot {
        WidgetHomeSnapshot(values: values, fetchedAt: fetchedAt, lastAttemptAt: date, lastAttemptSucceeded: false, source: source)
    }

    public static var empty: WidgetHomeSnapshot {
        WidgetHomeSnapshot(values: nil, fetchedAt: nil, lastAttemptAt: nil, lastAttemptSucceeded: false, source: "homekit")
    }
}

/// File store for the one home snapshot inside the App Group. A read
/// failure is data, not an error: nil means the widget draws without
/// the `home` namespace.
public struct HomeSnapshotStore: Sendable {
    public static let folder = "home-snapshots"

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

    public var snapshotURL: URL {
        snapshotsDirectory.appending(path: "home.json")
    }

    /// Nil for a missing or corrupt file.
    public func read() -> WidgetHomeSnapshot? {
        guard let data = try? Data(contentsOf: snapshotURL) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(WidgetHomeSnapshot.self, from: data)
    }

    public func write(_ snapshot: WidgetHomeSnapshot) throws {
        do {
            try FileManager.default.createDirectory(at: snapshotsDirectory, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(snapshot).write(
                to: snapshotURL,
                options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
            )
        } catch {
            throw SharedStoreError.writeFailed
        }
    }

    @discardableResult
    public func recordSuccess(values: HomeSnapshotValues, at date: Date, source: String) throws -> WidgetHomeSnapshot {
        let next = (read() ?? .empty).recordingSuccess(values: values, at: date, source: source)
        try write(next)
        return next
    }

    @discardableResult
    public func recordFailure(at date: Date) throws -> WidgetHomeSnapshot {
        let next = (read() ?? .empty).recordingFailure(at: date)
        try write(next)
        return next
    }

    /// Deletes the snapshot. Used when the account is deleted or no
    /// widget binds `home` any more.
    public func removeAll() {
        try? FileManager.default.removeItem(at: snapshotURL)
    }
}

// MARK: - Fetch

/// Reads display-ready home values. Implemented by the app target with
/// HomeKit; a protocol here so SharedStore stays Foundation only and the
/// coordinator is testable with a fake. A denied or unavailable read
/// returns values with that status (recorded as a success so the widget
/// stops showing accessories); a throw (homes never loaded) keeps the
/// last values, marked stale.
public protocol HomeClient: Sendable {
    func fetchHome(now: Date) async throws -> HomeSnapshotValues
}

/// Reads the home once and records the outcome in `HomeSnapshotStore`.
public struct HomeFetchCoordinator: Sendable {
    public let store: HomeSnapshotStore
    public let client: any HomeClient
    public let source: String

    public init(store: HomeSnapshotStore, client: any HomeClient, source: String = "homekit") {
        self.store = store
        self.client = client
        self.source = source
    }

    /// True when fresh values were written.
    @discardableResult
    public func refresh(at now: Date = .now) async -> Bool {
        do {
            let values = try await client.fetchHome(now: now)
            return (try? store.recordSuccess(values: values, at: now, source: source)) != nil
        } catch {
            _ = try? store.recordFailure(at: now)
            return false
        }
    }
}
