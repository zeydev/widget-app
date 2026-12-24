import Foundation

// Decides whether placed widgets are paused because a subscription ended.
//
// Display only. `BillingService.isPremium` (RevenueCat) stays the only answer
// to "is this user paid"; nothing here may unlock a feature. Every doubt ends
// in "not paused": a paying customer must never lose a widget to a bad read.

/// What RevenueCat last told the app, saved for the widget extension.
public struct WidgetAccessRecord: Codable, Equatable, Sendable {
    public var isActive: Bool
    /// When access ends or ended. Nil for lifetime access while active, and for
    /// someone who never subscribed while inactive.
    public var expiresAt: Date?
    /// When RevenueCat's server answered, not when the app read its cache.
    public var checkedAt: Date

    public init(isActive: Bool, expiresAt: Date?, checkedAt: Date) {
        self.isActive = isActive
        self.expiresAt = expiresAt
        self.checkedAt = checkedAt
    }

    /// The record to save after `previous`. A refunded lifetime purchase can
    /// come back with no date, so losing access is dated when it was first seen.
    public static func next(after previous: WidgetAccessRecord?, answer: WidgetAccessRecord) -> WidgetAccessRecord {
        guard !answer.isActive, answer.expiresAt == nil, let previous else { return answer }
        var record = answer
        record.expiresAt = previous.isActive ? answer.checkedAt : previous.expiresAt
        return record
    }
}

/// What StoreKit says on this device.
public enum StoreAccess: Equatable, Sendable {
    case entitled
    /// Expired, or in billing retry with Apple's own grace period over.
    case ended(Date)
    /// Refunded, or removed from Family Sharing.
    case revoked(Date)
    /// No answer. An empty answer counts as this, never as "not paid".
    case unknown
}

public struct WidgetPauseState: Equatable, Sendable {
    public var isPaused: Bool
    /// When the widget should ask again. Nil when its usual reload is enough.
    public var checkAgainAt: Date?

    public init(isPaused: Bool, checkAgainAt: Date? = nil) {
        self.isPaused = isPaused
        self.checkAgainAt = checkAgainAt
    }

    public static let running = WidgetPauseState(isPaused: false)
}

public enum WidgetAccessRule {
    /// The one switch. Off until the paywall is live: no widget pauses, whatever
    /// the store or the saved record says.
    public static let isEnforced = false

    /// Days a widget keeps working after access ends.
    public static let graceDays = 3
    static let grace = TimeInterval(graceDays) * 86_400

    /// How often a paused widget looks for a renewal made outside the app.
    static let pausedRecheck: TimeInterval = 60 * 60

    public static func state(
        record: WidgetAccessRecord?, store: StoreAccess, now: Date, isEnforced: Bool = isEnforced
    ) -> WidgetPauseState {
        guard isEnforced, let record else { return .running }
        if let pauseAt = pauseDate(record: record, store: store) {
            return pauseAt <= now ? paused(now: now) : WidgetPauseState(isPaused: false, checkAgainAt: pauseAt)
        }
        // Still paid. Ask again when the known period and its grace are over.
        guard let due = record.expiresAt?.addingTimeInterval(grace), due > now else { return .running }
        return WidgetPauseState(isPaused: false, checkAgainAt: due)
    }

    public static func paused(now: Date) -> WidgetPauseState {
        WidgetPauseState(isPaused: true, checkAgainAt: now.addingTimeInterval(pausedRecheck))
    }

    /// Nil when nothing proves that access ended.
    static func pauseDate(record: WidgetAccessRecord, store: StoreAccess) -> Date? {
        // Lifetime access, or someone who never subscribed.
        guard let expiresAt = record.expiresAt else { return nil }
        let due = expiresAt.addingTimeInterval(grace)
        switch store {
        case .entitled:
            return nil
        case let .ended(date):
            return max(due, date.addingTimeInterval(grace))
        case let .revoked(date):
            // RevenueCat saw access after the refund, so they bought again.
            if record.isActive, record.checkedAt > date { return max(due, date.addingTimeInterval(grace)) }
            return date.addingTimeInterval(grace)
        case .unknown:
            // The saved record alone is never proof, not even "not active":
            // people pay again in the App Store without opening Sill.
            return nil
        }
    }
}

/// The words on a paused widget.
public enum WidgetPauseText {
    public static let action = "Tap to turn it back on"

    /// Shortens the name, never the "is paused" part. Nil keeps the full name,
    /// which is what VoiceOver reads.
    public static func title(name: String, limit: Int? = nil) -> String {
        var name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { return "This widget is paused" }
        if let limit, name.count > limit {
            name = name.prefix(limit).trimmingCharacters(in: .whitespacesAndNewlines) + "…"
        }
        return "\(name) is paused"
    }
}

/// `widget-access.json` in the App Group. The app writes, the widget reads.
public struct WidgetAccessStore: Sendable {
    private struct Contents: Codable {
        var record: WidgetAccessRecord?
        var simulatesPause: Bool?
    }

    public let fileURL: URL

    public init(directory: URL) {
        fileURL = directory.appendingPathComponent("widget-access.json")
    }

    public init?(appGroup: String?) {
        guard let store = DesignStore(appGroup: appGroup) else { return nil }
        self.init(directory: store.directory)
    }

    /// Nil for a missing or unreadable file, which means "not paused".
    public var record: WidgetAccessRecord? { contents.record }

    /// Set only from the Developer menu, and read only by builds that have it.
    public var simulatesPause: Bool { contents.simulatesPause ?? false }

    /// Saves RevenueCat's answer. True when the widgets should reload.
    public func save(_ answer: WidgetAccessRecord) throws -> Bool {
        var contents = contents
        let previous = contents.record
        let record = WidgetAccessRecord.next(after: previous, answer: answer)
        contents.record = record
        try write(contents)
        return previous?.isActive != record.isActive || previous?.expiresAt != record.expiresAt
    }

    public func setSimulatesPause(_ on: Bool) throws {
        var contents = contents
        contents.simulatesPause = on
        try write(contents)
    }

    private var contents: Contents {
        guard let data = try? Data(contentsOf: fileURL),
              let contents = try? JSONDecoder().decode(Contents.self, from: data)
        else { return Contents() }
        return contents
    }

    private func write(_ contents: Contents) throws {
        try JSONEncoder().encode(contents).write(to: fileURL, options: .atomic)
    }
}
