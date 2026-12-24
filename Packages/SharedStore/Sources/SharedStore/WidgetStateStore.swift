import Darwin
import Foundation

/// One value a widget button can write. Encoded as a single-key object such
/// as `{"number": 1.5}`, so the file stays readable and a future case can be
/// added without reshaping the stored ones.
public enum InteractionValue: Codable, Equatable, Sendable {
    case number(Double)
    case bool(Bool)
    case string(String)

    private enum CodingKeys: String, CodingKey {
        case number
        case bool
        case string
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let value = try container.decodeIfPresent(Double.self, forKey: .number) {
            self = .number(value)
            return
        }
        if let value = try container.decodeIfPresent(Bool.self, forKey: .bool) {
            self = .bool(value)
            return
        }
        if let value = try container.decodeIfPresent(String.self, forKey: .string) {
            self = .string(value)
            return
        }
        throw DecodingError.dataCorruptedError(
            forKey: .number, in: container,
            debugDescription: "InteractionValue object has no number, bool, or string key"
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case let .number(value):
            try container.encode(value, forKey: .number)
        case let .bool(value):
            try container.encode(value, forKey: .bool)
        case let .string(value):
            try container.encode(value, forKey: .string)
        }
    }
}

/// The per-widget values widget buttons mutate, plus when each key last
/// changed. Missing file means `.empty`: the widget draws its defaults.
public struct WidgetInteractionState: Codable, Equatable, Sendable {
    public var values: [String: InteractionValue]
    public var changedAt: [String: Date]

    public init(
        values: [String: InteractionValue] = [:],
        changedAt: [String: Date] = [:]
    ) {
        self.values = values
        self.changedAt = changedAt
    }

    public static let empty = WidgetInteractionState()

    /// The state as it counts on the day of `now`. A key ending in `Today`
    /// belongs to one local day, so a value from an earlier day is gone.
    public func current(at now: Date, calendar: Calendar = .current) -> WidgetInteractionState {
        let stale = changedAt.filter { key, date in
            key.hasSuffix("Today") && date < calendar.startOfDay(for: now)
        }.keys
        guard !stale.isEmpty else { return self }
        var next = self
        for key in stale {
            next.values[key] = nil
            next.changedAt[key] = nil
        }
        return next
    }

    /// Applies one button action and stamps the key with `now`. Total by
    /// design: a key holding the wrong kind reads as its zero value, and a
    /// `set` with no value changes nothing, so a stale design cannot crash
    /// a tap.
    public func applying(_ action: InteractionAction, at now: Date) -> WidgetInteractionState {
        // Yesterday's count must not carry into today's first tap.
        let today = current(at: now)
        var next = today
        switch action.kind {
        case .increment:
            next.values[action.stateKey] = .number(today.number(at: action.stateKey) + (action.amount ?? 1))
        case .decrement:
            next.values[action.stateKey] = .number(today.number(at: action.stateKey) - (action.amount ?? 1))
        case .toggle:
            next.values[action.stateKey] = .bool(!today.bool(at: action.stateKey))
        case .set:
            guard let value = action.value else { return self }
            next.values[action.stateKey] = value
        }
        next.changedAt[action.stateKey] = now
        return next
    }

    private func number(at key: String) -> Double {
        guard case let .number(value) = values[key] else { return 0 }
        return value
    }

    private func bool(at key: String) -> Bool {
        guard case let .bool(value) = values[key] else { return false }
        return value
    }
}

/// What a widget button asks the state to do.
public enum InteractionActionKind: String, Codable, Equatable, Sendable, CaseIterable {
    case increment
    case decrement
    case toggle
    case set
}

/// One button press, before it is applied. `amount` is for increment and
/// decrement; `value` is for set.
public struct InteractionAction: Equatable, Sendable {
    public var kind: InteractionActionKind
    public var stateKey: String
    public var amount: Double?
    public var value: InteractionValue?

    public init(
        kind: InteractionActionKind,
        stateKey: String,
        amount: Double? = nil,
        value: InteractionValue? = nil
    ) {
        self.kind = kind
        self.stateKey = stateKey
        self.amount = amount
        self.value = value
    }

    /// Keep in sync with `ButtonFields.isValidStateKey` in WidgetCore, plus
    /// the 400 character bound enforced here at the intent boundary.
    public static func isValidStateKey(_ key: String) -> Bool {
        guard key.count <= 400,
              let first = key.first, first.isASCII, first.isLetter
        else { return false }
        return key.allSatisfy {
            $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_")
        }
    }
}

/// File store for per-widget interaction state inside the App Group.
///
/// One file per widget id under `widget-state/`. The app process and every
/// widget process share it. Updates are read-modify-write serialized under
/// an advisory lock when the lock is taken. If the lock cannot be taken
/// within a short bound, the update proceeds unlocked and whole-file
/// last-write-wins may lose a tap silently. Reset and tap resolve in
/// lock-acquisition order (a tap acquiring after a reset recreates its
/// single key), and `changedAt` has whole-second precision.
public struct WidgetStateStore: Sendable {
    public static let folder = "widget-state"

    public let directory: URL

    /// How long `update` and `reset` wait for the advisory lock before
    /// proceeding unlocked. Production default is 0.25 seconds; tests that
    /// measure exactness under contention pass a generous value.
    public var lockTimeout: TimeInterval

    /// Tests and previews pass a temporary directory.
    public init(directory: URL, lockTimeout: TimeInterval = 0.25) {
        self.directory = directory
        self.lockTimeout = lockTimeout
    }

    /// Nil when the App Group is not configured.
    public init?(appGroup: String?, lockTimeout: TimeInterval = 0.25) {
        guard let appGroup, !appGroup.isEmpty,
              let container = FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: appGroup
              )
        else { return nil }
        self.init(directory: container, lockTimeout: lockTimeout)
    }

    public var stateDirectory: URL {
        directory.appending(path: Self.folder)
    }

    public func stateURL(id: String) -> URL {
        stateDirectory.appending(path: "\(DesignStore.component(id))-state.json")
    }

    // MARK: Reads

    /// Nil for a missing or corrupt file.
    public func read(id: String) -> WidgetInteractionState? {
        guard let data = try? Data(contentsOf: stateURL(id: id)) else { return nil }
        return try? Self.makeDecoder().decode(WidgetInteractionState.self, from: data)
    }

    // MARK: Updates

    /// Reads the current state inside an exclusive lock when the lock is
    /// taken, applies the action, and writes it back atomically. If the
    /// lock cannot be taken within its bound, the update proceeds unlocked
    /// and whole-file last-write-wins may lose a tap silently. Reset and
    /// tap resolve in lock-acquisition order: a tap acquiring after a
    /// reset recreates its single key. `changedAt` has whole-second
    /// precision through the ISO 8601 encoder.
    @discardableResult
    public func update(
        id: String,
        action: InteractionAction,
        at now: Date
    ) throws -> WidgetInteractionState {
        let url = stateURL(id: id)
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        let lock = acquireLock(for: Self.lockURL(for: url))
        defer { Self.releaseLock(lock) }

        let next = (read(id: id) ?? .empty).applying(action, at: now)
        try write(next, to: url)
        return next
    }

    /// Removes the state file, so the widget falls back to its defaults.
    /// Deleting a design calls this too: for state, reset and delete are the
    /// same operation.
    public func reset(id: String) {
        let url = stateURL(id: id)
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        let lock = acquireLock(for: Self.lockURL(for: url))
        defer { Self.releaseLock(lock) }
        try? FileManager.default.removeItem(at: url)
    }

    /// Deletes every widget-state file and lock file. Used when the account
    /// is deleted: widget state is device-local and carries no owner
    /// envelope, so account deletion removes it all. Lock files are removed
    /// only while holding them, as in `removeOrphans`; a contended lock is
    /// skipped.
    public func removeAll() {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: stateDirectory, includingPropertiesForKeys: nil
        )) ?? []
        for file in files where file.pathExtension == "json" {
            let stem = file.deletingPathExtension().lastPathComponent
            guard stem.hasSuffix("-state") else { continue }
            try? FileManager.default.removeItem(at: file)
        }
        for file in files where file.lastPathComponent.hasSuffix("-state.json.lock") {
            guard let lock = Self.tryAcquireLock(for: file) else { continue }
            try? FileManager.default.removeItem(at: file)
            Self.releaseLock(lock)
        }
    }

    /// Deletes state files whose ids are no longer kept. Mirrors
    /// `WeatherSnapshotStore.removeOrphans`: one file per widget, named
    /// `<component(id)>-state.json`. Orphan lock files are swept too, each
    /// removed only while holding its lock.
    public func removeOrphans(keeping ids: Set<String>) {
        let kept = Set(ids.map { DesignStore.component($0) })
        let files = (try? FileManager.default.contentsOfDirectory(
            at: stateDirectory, includingPropertiesForKeys: nil
        )) ?? []
        for file in files where file.pathExtension == "json" {
            let stem = file.deletingPathExtension().lastPathComponent
            guard stem.hasSuffix("-state") else { continue }
            let idPart = String(stem.dropLast(6))
            if !kept.contains(idPart) {
                try? FileManager.default.removeItem(at: file)
            }
        }
        // Sweep orphan lock files independently: a lock can outlive its
        // state file. Remove each only while holding it; a contended lock
        // is skipped so the next publish retries.
        for file in files where file.lastPathComponent.hasSuffix("-state.json.lock") {
            let component = String(
                file.lastPathComponent.dropLast("-state.json.lock".count)
            )
            guard !kept.contains(component) else { continue }
            guard let lock = Self.tryAcquireLock(for: file) else { continue }
            try? FileManager.default.removeItem(at: file)
            Self.releaseLock(lock)
        }
    }

    // MARK: Locking

    private static func lockURL(for url: URL) -> URL {
        url.appendingPathExtension("lock")
    }

    // VERIFY: flock cross-process behaviour in the App Group sandbox needs
    // device confirmation.
    // ponytail: if the lock itself cannot be taken, update proceeds unlocked
    // rather than throwing away the tap.
    private func acquireLock(for url: URL) -> Int32? {
        let fd = url.path.withCString {
            open($0, O_CREAT | O_RDWR | O_CLOEXEC, mode_t(0o644))
        }
        guard fd >= 0 else { return nil }
        // Monotonic deadline: a wall-clock change must not extend or
        // shorten the wait.
        let deadline = DispatchTime.now().uptimeNanoseconds
            + UInt64(max(0, lockTimeout) * 1_000_000_000)
        while true {
            if flock(fd, LOCK_EX | LOCK_NB) == 0 {
                return fd
            }
            let failure = errno
            if DispatchTime.now().uptimeNanoseconds >= deadline {
                close(fd)
                return nil
            }
            if failure == EINTR {
                continue
            }
            Thread.sleep(forTimeInterval: 0.005)
        }
    }

    /// Single non-blocking attempt, for orphan lock sweeps. Nil when the
    /// lock is contended or cannot be opened.
    private static func tryAcquireLock(for url: URL) -> Int32? {
        let fd = url.path.withCString {
            open($0, O_CREAT | O_RDWR | O_CLOEXEC, mode_t(0o644))
        }
        guard fd >= 0 else { return nil }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            close(fd)
            return nil
        }
        return fd
    }

    private static func releaseLock(_ fd: Int32?) {
        guard let fd else { return }
        flock(fd, LOCK_UN)
        close(fd)
    }

    // MARK: Internals

    private func write(_ state: WidgetInteractionState, to url: URL) throws {
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try Self.makeEncoder().encode(state).write(
                to: url,
                options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
            )
        } catch {
            throw SharedStoreError.writeFailed
        }
    }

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
