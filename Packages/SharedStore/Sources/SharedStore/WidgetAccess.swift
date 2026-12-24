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
}

/// What StoreKit says on this device, for one purchase or for all of them.
public enum StoreAccess: Equatable, Sendable {
    /// Paid. `until` is nil for a lifetime purchase, and in the past while
    /// Apple's Billing Grace Period runs.
    case entitled(until: Date?)
    case ended(Date)
    /// Refunded, or removed from Family Sharing.
    case revoked(Date)
    /// No answer. An empty answer counts as this, never as "not paid".
    case unknown

    /// StoreKit's renewal states, without StoreKit, so the rule can be tested.
    public enum Renewal: Sendable {
        case paid, retrying, expired, revoked, other
    }

    /// Reads one subscription.
    public static func subscription(
        _ renewal: Renewal, endsAt: Date?, graceEndsAt: Date?, revokedAt: Date?, hasEndReason: Bool
    ) -> StoreAccess {
        let end = [endsAt, graceEndsAt].compactMap { $0 }.max()
        switch renewal {
        case .paid:
            return .entitled(until: end)
        case .retrying:
            return end.map(StoreAccess.ended) ?? .unknown
        case .expired:
            // No reason means this phone only knows an old period that has run
            // out, for example offline since the renewal.
            guard hasEndReason, let end else { return .unknown }
            return .ended(end)
        case .revoked:
            return revokedAt.map(StoreAccess.revoked) ?? .unknown
        case .other:
            return .unknown
        }
    }

    /// One answer for all purchases: any paid one wins, then any doubt, then the
    /// one that ended last.
    public static func combined(_ all: [StoreAccess]) -> StoreAccess {
        var paidUntil: [Date?] = []
        var hasDoubt = false
        var last: (date: Date, access: StoreAccess)?
        for access in all {
            switch access {
            case let .entitled(until):
                paidUntil.append(until)
            case .unknown:
                hasDoubt = true
            case let .ended(date), let .revoked(date):
                if last.map({ date > $0.date }) ?? true { last = (date, access) }
            }
        }
        if !paidUntil.isEmpty {
            let dates = paidUntil.compactMap { $0 }
            return .entitled(until: dates.count == paidUntil.count ? dates.max() : nil)
        }
        return hasDoubt ? .unknown : last?.access ?? .unknown
    }
}

public enum WidgetPauseState: Equatable, Sendable {
    /// `checkAgainAt` is nil when the widget's usual reload is enough.
    case running(checkAgainAt: Date?)
    case paused(checkAgainAt: Date)

    public var isPaused: Bool {
        if case .paused = self { return true }
        return false
    }

    public var checkAgainAt: Date? {
        switch self {
        case let .running(date): date
        case let .paused(date): date
        }
    }
}

/// There is no extra time of our own. When a payment fails, Apple's Billing Grace
/// Period (App Store Connect, 16 days) keeps StoreKit and RevenueCat saying "paid".
public enum WidgetAccessRule {
    /// The one switch. Off until the paywall is live: no widget pauses, whatever
    /// the store or the saved record says.
    public static let isEnforced = false

    /// How often to look again when no date says when the answer changes: while
    /// paused, and during Apple's grace period.
    static let recheck: TimeInterval = 60 * 60

    /// RevenueCat can still say "active" for a while after a refund.
    static let refundDelay: TimeInterval = 24 * 60 * 60

    public static func state(
        record: WidgetAccessRecord?, store: StoreAccess, now: Date, isEnforced: Bool = isEnforced
    ) -> WidgetPauseState {
        guard isEnforced, let record else { return .running(checkAgainAt: nil) }
        switch store {
        case .unknown:
            // The saved record alone is never proof, not even "not active":
            // people pay again in the App Store without opening Sill.
            // Once its period is over, ask hourly: StoreKit may have timed
            // out or been offline right when access ended.
            return .running(checkAgainAt: record.expiresAt.map {
                $0 > now ? $0 : now.addingTimeInterval(recheck)
            })
        case let .entitled(until):
            return .running(checkAgainAt: until.map { $0 > now ? $0 : now.addingTimeInterval(recheck) })
        case let .ended(date):
            return pausing(at: laterEnd(of: record, than: date), now: now)
        case let .revoked(date):
            // Still active a day after the refund: they have access another way.
            let hasOtherAccess = record.isActive && record.checkedAt > date.addingTimeInterval(refundDelay)
            return pausing(at: hasOtherAccess ? laterEnd(of: record, than: date) : date, now: now)
        }
    }

    public static func paused(now: Date) -> WidgetPauseState {
        .paused(checkAgainAt: now.addingTimeInterval(recheck))
    }

    /// StoreKit does not know access given in RevenueCat, so the later end wins.
    /// Nil when RevenueCat says access has no end.
    private static func laterEnd(of record: WidgetAccessRecord, than date: Date) -> Date? {
        guard let expiresAt = record.expiresAt else { return record.isActive ? nil : date }
        return max(expiresAt, date)
    }

    private static func pausing(at date: Date?, now: Date) -> WidgetPauseState {
        guard let date else { return .running(checkAgainAt: nil) }
        return date <= now ? paused(now: now) : .running(checkAgainAt: date)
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
    public var record: WidgetAccessRecord? { (try? read())?.record }

    /// Set only from the Developer menu, and read only by builds that have it.
    public var simulatesPause: Bool { (try? read())?.simulatesPause ?? false }

    /// Saves RevenueCat's answer. True when the saved record changed, which
    /// includes `checkedAt` because the refund rule uses it.
    public func save(_ record: WidgetAccessRecord) throws -> Bool {
        var contents = try read()
        let previous = contents.record
        contents.record = record
        try write(contents)
        return previous != record
    }

    public func setSimulatesPause(_ on: Bool) throws {
        var contents = try read()
        contents.simulatesPause = on
        try write(contents)
    }

    /// Throws when the file is there but cannot be read, so a failed read is
    /// never saved back as empty. Broken JSON cannot be recovered and starts over.
    private func read() throws -> Contents {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return Contents() }
        let data = try Data(contentsOf: fileURL)
        return (try? JSONDecoder().decode(Contents.self, from: data)) ?? Contents()
    }

    private func write(_ contents: Contents) throws {
        try JSONEncoder().encode(contents).write(to: fileURL, options: .atomic)
    }
}
