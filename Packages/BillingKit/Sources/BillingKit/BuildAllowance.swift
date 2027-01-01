import Foundation

/// Monthly allowance of AI widget builds and changes for Premium subscribers.
///
/// One shared pool covers creating a new widget and applying an AI change to
/// an existing one. Monthly and yearly subscribers both get the same 100 each
/// UTC calendar month; nothing rolls over. Previews, placing widgets, opening
/// existing widgets and failed requests do not consume the allowance.
///
/// Deliberately Foundation-only and synchronous: the app target owns UI and
/// RevenueCat, while this file owns the counting, rollover and reservation
/// rules so they can be unit tested without a simulator.
public enum BuildAllowanceLimit {
    public static let monthly = 100
    public static let warningThreshold = 10
    /// A reservation left behind by a killed app is refunded after this long.
    public static let reservationLifetime: TimeInterval = 15 * 60
    /// Rapid repeated attempts at the limit are throttled instead of rewriting state.
    public static let refusalCooldown: TimeInterval = 1
}

/// The kind of action a caller is about to take. Only an AI create or change
/// consumes the allowance; everything else stays free, including at the limit.
public enum BuildAllowanceAction: String, CaseIterable, Sendable {
    case create
    case change
    case preview
    case place
    case open

    public var consumesAllowance: Bool {
        switch self {
        case .create, .change: return true
        case .preview, .place, .open: return false
        }
    }
}

/// RevenueCat's `PeriodType.trial` maps to `.trial` while active; every other
/// active period (normal, intro, prepaid) is paid. `.none` when not premium.
public enum PremiumPhase: String, Codable, Equatable, Sendable {
    case none
    case trial
    case paid
}

public enum BuildAllowanceError: Error, Equatable, LocalizedError, Sendable {
    case ownerMismatch
    case storageUnavailable

    public var errorDescription: String? {
        switch self {
        case .ownerMismatch:
            return "Usage for another account cannot be used."
        case .storageUnavailable:
            return "Couldn't check your builds and changes right now. Try again."
        }
    }
}

public struct BuildAllowanceReservation: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let createdAt: Date

    public init(id: UUID = UUID(), createdAt: Date) {
        self.id = id
        self.createdAt = createdAt
    }
}

public struct BuildAllowanceStatus: Equatable, Sendable {
    public let limit: Int
    /// Includes reservations so concurrent requests cannot overbook.
    public let used: Int
    /// Successful work only. In-flight requests can still be refunded.
    public let committed: Int
    public let remaining: Int
    /// First instant of the next UTC calendar month.
    public let resetsAt: Date
    public let periodKey: String
    /// False for non-premium accounts, where the paid allowance is not applied.
    public let isEnforced: Bool

    public var shouldWarn: Bool {
        isEnforced && limit - committed <= BuildAllowanceLimit.warningThreshold
    }

    public var isAtLimit: Bool {
        isEnforced && remaining == 0
    }

    init(
        limit: Int, used: Int, committed: Int, remaining: Int, resetsAt: Date,
        periodKey: String, isEnforced: Bool
    ) {
        self.limit = limit
        self.used = used
        self.committed = committed
        self.remaining = remaining
        self.resetsAt = resetsAt
        self.periodKey = periodKey
        self.isEnforced = isEnforced
    }
}

public enum BuildAllowanceDecision: Equatable, Sendable {
    /// A nil reservation means no allowance was needed: either the account is
    /// not premium, or the action does not consume builds and changes.
    case allowed(BuildAllowanceReservation?)
    case denied(BuildAllowanceStatus)
    case throttled(BuildAllowanceStatus, retryAfter: TimeInterval)
}

/// Reset cadence is the UTC calendar month. Main has no subscription anchor
/// date exposed by RevenueCat, so the only special reset is the trial-to-paid
/// transition, detected from `PremiumPhase` when it is first observed.
public enum BuildAllowancePeriod {
    public static func utcCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? TimeZone(identifier: "UTC") ?? .current
        return calendar
    }

    /// Stable `yyyy-MM` key in UTC.
    public static func key(for date: Date) -> String {
        let components = utcCalendar().dateComponents([.year, .month], from: date)
        let year = components.year ?? 1970
        let month = components.month ?? 1
        return String(format: "%04d-%02d", year, month)
    }

    /// The first instant of the next UTC calendar month.
    public static func nextReset(after date: Date) -> Date {
        let calendar = utcCalendar()
        let components = calendar.dateComponents([.year, .month], from: date)
        var year = components.year ?? 1970
        var month = components.month ?? 1
        month += 1
        if month > 12 {
            month = 1
            year += 1
        }
        let start = DateComponents(
            timeZone: calendar.timeZone,
            year: year, month: month, day: 1,
            hour: 0, minute: 0, second: 0
        )
        return calendar.date(from: start) ?? date
    }
}

public enum BuildAllowanceCopy {
    public static let paywallLine = "Up to 100 widget builds and changes a month."

    public static func usage(
        used: Int, limit: Int = BuildAllowanceLimit.monthly
    ) -> String {
        "Widget builds and changes: \(used) of \(limit) used this month"
    }

    public static func limitMessage(resetDate: String) -> String {
        "You've used all \(BuildAllowanceLimit.monthly) builds and changes this month. It resets on \(resetDate)."
    }

    public static func warning(remaining: Int, resetDate: String) -> String {
        let noun = remaining == 1 ? "build or change" : "builds and changes"
        return "Only \(remaining) \(noun) left this month. Resets on \(resetDate)."
    }
}

/// Persisted per-owner state for one service. One file per owner in
/// `FileBuildAllowanceStore`; the owner id is checked again on load so one
/// account's usage can never be shown or charged to another.
public struct BuildAllowanceState: Codable, Equatable, Sendable {
    public let ownerId: String
    public var periodKey: String
    public var consumed: Int
    public var reservations: [BuildAllowanceReservation]
    public var premiumPhase: PremiumPhase
    public var lastRefusalAt: Date?

    public init(
        ownerId: String, periodKey: String, consumed: Int = 0,
        reservations: [BuildAllowanceReservation] = [],
        premiumPhase: PremiumPhase = .none, lastRefusalAt: Date? = nil
    ) {
        self.ownerId = ownerId
        self.periodKey = periodKey
        self.consumed = consumed
        self.reservations = reservations
        self.premiumPhase = premiumPhase
        self.lastRefusalAt = lastRefusalAt
    }

    public var used: Int {
        min(BuildAllowanceLimit.monthly, max(0, consumed) + reservations.count)
    }

    func normalized() -> BuildAllowanceState {
        var copy = self
        copy.consumed = min(max(0, copy.consumed), BuildAllowanceLimit.monthly)
        var seen = Set<UUID>()
        var unique: [BuildAllowanceReservation] = []
        for reservation in copy.reservations where seen.insert(reservation.id).inserted {
            if copy.consumed + unique.count < BuildAllowanceLimit.monthly {
                unique.append(reservation)
            }
        }
        copy.reservations = unique
        return copy
    }

    /// Applies month rollover, the trial-to-paid reset, stale reservation
    /// expiry, and records the current premium phase. Returns whether state
    /// changed and should be persisted.
    @discardableResult
    mutating func refresh(now: Date, isPremium: Bool, phase: PremiumPhase) -> Bool {
        var changed = false
        let currentPeriod = BuildAllowancePeriod.key(for: now)
        let trialBecamePaid = isPremium && phase == .paid && premiumPhase == .trial
        if currentPeriod != periodKey {
            periodKey = currentPeriod
            consumed = 0
            reservations = []
            lastRefusalAt = nil
            changed = true
        } else if trialBecamePaid {
            consumed = 0
            reservations = []
            lastRefusalAt = nil
            changed = true
        }
        if isPremium && premiumPhase != phase {
            premiumPhase = phase
            changed = true
        }
        let before = reservations.count
        reservations.removeAll {
            now.timeIntervalSince($0.createdAt) > BuildAllowanceLimit.reservationLifetime
        }
        if reservations.count != before {
            changed = true
        }
        return changed
    }

    func status(now: Date, isEnforced: Bool) -> BuildAllowanceStatus {
        let usedCount = used
        return BuildAllowanceStatus(
            limit: BuildAllowanceLimit.monthly,
            used: usedCount,
            committed: max(0, min(usedCount, consumed)),
            remaining: max(0, BuildAllowanceLimit.monthly - usedCount),
            resetsAt: BuildAllowancePeriod.nextReset(after: now),
            periodKey: periodKey,
            isEnforced: isEnforced
        )
    }

    mutating func reserve(
        action: BuildAllowanceAction, now: Date, isPremium: Bool, phase: PremiumPhase
    ) -> (BuildAllowanceDecision, Bool) {
        var changed = refresh(now: now, isPremium: isPremium, phase: phase)
        let current = status(now: now, isEnforced: isPremium)
        guard isPremium, action.consumesAllowance else {
            return (.allowed(nil), changed)
        }
        if current.remaining == 0 {
            if let last = lastRefusalAt {
                let elapsed = now.timeIntervalSince(last)
                if elapsed >= 0, elapsed < BuildAllowanceLimit.refusalCooldown {
                    return (
                        .throttled(
                            current,
                            retryAfter: BuildAllowanceLimit.refusalCooldown - elapsed
                        ),
                        changed
                    )
                }
            }
            lastRefusalAt = now
            changed = true
            return (.denied(current), changed)
        }
        if lastRefusalAt != nil {
            lastRefusalAt = nil
            changed = true
        }
        let reservation = BuildAllowanceReservation(createdAt: now)
        reservations.append(reservation)
        return (.allowed(reservation), true)
    }

    @discardableResult
    mutating func commit(
        _ reservation: BuildAllowanceReservation, now: Date,
        isPremium: Bool, phase: PremiumPhase
    ) -> Bool {
        let changed = refresh(now: now, isPremium: isPremium, phase: phase)
        guard let index = reservations.firstIndex(where: { $0.id == reservation.id }) else {
            return changed
        }
        reservations.remove(at: index)
        consumed = min(BuildAllowanceLimit.monthly, consumed + 1)
        return true
    }

    @discardableResult
    mutating func refund(_ reservation: BuildAllowanceReservation) -> Bool {
        guard let index = reservations.firstIndex(where: { $0.id == reservation.id }) else {
            return false
        }
        reservations.remove(at: index)
        return true
    }

    mutating func reset(now: Date, isPremium: Bool, phase: PremiumPhase) {
        _ = refresh(now: now, isPremium: isPremium, phase: phase)
        consumed = 0
        reservations = []
        lastRefusalAt = nil
    }

    mutating func simulateAtLimit(now: Date, isPremium: Bool, phase: PremiumPhase) {
        _ = refresh(now: now, isPremium: isPremium, phase: phase)
        consumed = BuildAllowanceLimit.monthly
        reservations = []
        lastRefusalAt = nil
    }
}

public protocol BuildAllowanceStore: Sendable {
    func load(ownerId: String) throws -> BuildAllowanceState?
    func save(_ state: BuildAllowanceState) throws
}

/// Applies the persisted state atomically: one owner file, one lock, and a
/// save only after the new state is durable. A failed load or save never
/// resets usage to zero.
public struct FileBuildAllowanceStore: BuildAllowanceStore {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    public func load(ownerId: String) throws -> BuildAllowanceState? {
        let url = fileURL(ownerId: ownerId)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(BuildAllowanceState.self, from: data)
    }

    public func save(_ state: BuildAllowanceState) throws {
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true
        )
        let data = try JSONEncoder().encode(state)
        let url = fileURL(ownerId: state.ownerId)
        #if canImport(Darwin)
        try data.write(
            to: url,
            options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        )
        #else
        try data.write(to: url, options: .atomic)
        #endif
    }

    func fileURL(ownerId: String) -> URL {
        let hex = ownerId.utf8.map { String(format: "%02x", $0) }.joined()
        let name = hex.isEmpty ? "owner" : hex
        return directory.appendingPathComponent("build-allowance-\(name).json")
    }
}

/// Serialized, owner-scoped allowance service. Reserve before starting an AI
/// request, commit once it applies a design, or refund it on failure, cancel
/// or no-op. Calls are synchronous under a lock so two concurrent requests
/// cannot both take the last build or change.
public final class BuildAllowanceService: @unchecked Sendable {
    public let ownerId: String
    private let store: any BuildAllowanceStore
    private let lock = NSLock()
    private var state: BuildAllowanceState?

    public init(ownerId: String, store: any BuildAllowanceStore) {
        self.ownerId = ownerId
        self.store = store
    }

    public func status(
        isPremium: Bool, phase: PremiumPhase, now: Date = Date()
    ) throws -> BuildAllowanceStatus {
        try withState(now: now, isPremium: isPremium, phase: phase) { state in
            let changed = state.refresh(now: now, isPremium: isPremium, phase: phase)
            return (state.status(now: now, isEnforced: isPremium), changed)
        }
    }

    public func reserve(
        action: BuildAllowanceAction, isPremium: Bool, phase: PremiumPhase,
        now: Date = Date()
    ) throws -> BuildAllowanceDecision {
        try withState(now: now, isPremium: isPremium, phase: phase) { state in
            let result = state.reserve(
                action: action, now: now, isPremium: isPremium, phase: phase
            )
            return (result.0, result.1)
        }
    }

    public func commit(
        _ reservation: BuildAllowanceReservation, isPremium: Bool,
        phase: PremiumPhase, now: Date = Date()
    ) throws {
        _ = try withState(now: now, isPremium: isPremium, phase: phase) { state in
            ((), state.commit(
                reservation, now: now, isPremium: isPremium, phase: phase
            ))
        }
    }

    public func refund(
        _ reservation: BuildAllowanceReservation, now: Date = Date()
    ) throws {
        _ = try withState(now: now, isPremium: false, phase: .none) { state in
            ((), state.refund(reservation))
        }
    }

    public func resetCurrentPeriod(
        isPremium: Bool, phase: PremiumPhase, now: Date = Date()
    ) throws {
        _ = try withState(now: now, isPremium: isPremium, phase: phase) { state in
            state.reset(now: now, isPremium: isPremium, phase: phase)
            return ((), true)
        }
    }

    public func simulateAtLimit(
        isPremium: Bool, phase: PremiumPhase, now: Date = Date()
    ) throws {
        _ = try withState(now: now, isPremium: isPremium, phase: phase) { state in
            state.simulateAtLimit(now: now, isPremium: isPremium, phase: phase)
            return ((), true)
        }
    }

    private func withState<T>(
        now: Date, isPremium: Bool, phase: PremiumPhase,
        _ body: (inout BuildAllowanceState) throws -> (T, Bool)
    ) throws -> T {
        lock.lock()
        defer { lock.unlock() }
        var current: BuildAllowanceState
        if let existing = state {
            current = existing
        } else {
            do {
                if let saved = try store.load(ownerId: ownerId) {
                    guard saved.ownerId == ownerId else {
                        throw BuildAllowanceError.ownerMismatch
                    }
                    current = saved.normalized()
                } else {
                    var fresh = BuildAllowanceState(
                        ownerId: ownerId,
                        periodKey: BuildAllowancePeriod.key(for: now)
                    )
                    _ = fresh.refresh(now: now, isPremium: isPremium, phase: phase)
                    current = fresh
                }
            } catch let error as BuildAllowanceError {
                throw error
            } catch {
                throw BuildAllowanceError.storageUnavailable
            }
        }
        let original = current
        let (result, changed) = try body(&current)
        if changed && current != original {
            do {
                try store.save(current)
            } catch {
                throw BuildAllowanceError.storageUnavailable
            }
        }
        state = current
        return result
    }
}
