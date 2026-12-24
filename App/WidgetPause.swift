import Foundation
import SharedStore
import StoreKit

// Compiled into the app and the widget extension (see project.yml).

/// Whether placed widgets are paused right now. The rule is in SharedStore;
/// this file only asks StoreKit.
enum WidgetPause {
    /// The Developer menu, and so the simulated pause, exists only here. An App
    /// Store build ignores a simulation left on by a test build.
    #if DEBUG || SILL_TESTFLIGHT
    private static let allowsSimulation = true
    #else
    private static let allowsSimulation = false
    #endif

    static func current(now: Date = .now) async -> WidgetPauseState {
        if isSimulated { return WidgetAccessRule.paused(now: now) }
        guard WidgetAccessRule.isEnforced,
              let record = WidgetAccessStore(appGroup: Bundle.main.appGroupID)?.record
        else { return .running(checkAgainAt: nil) }
        return WidgetAccessRule.state(record: record, store: await storeAccess(), now: now)
    }

    /// Whether a paused card may draw instead of the design, so a placeholder
    /// must not show the design preview first.
    static var hidesDesign: Bool { isSimulated || WidgetAccessRule.isEnforced }

    private static var isSimulated: Bool {
        allowsSimulation && WidgetAccessStore(appGroup: Bundle.main.appGroupID)?.simulatesPause == true
    }

    /// StoreKit's answer, or `.unknown` after five seconds. A widget gets
    /// little time to run, and a slow store must not cost it its timeline.
    private static func storeAccess() async -> StoreAccess {
        // Not a task group: that would still wait for a StoreKit call that
        // ignores cancellation.
        let (answers, answer) = AsyncStream.makeStream(of: StoreAccess.self)
        let read = Task { answer.yield(await readStore()) }
        let timeout = Task {
            try? await Task.sleep(for: .seconds(5))
            answer.yield(.unknown)
        }
        defer {
            read.cancel()
            timeout.cancel()
        }
        for await first in answers { return first }
        return .unknown
    }

    // VERIFY: on a device, inside the widget. Apple's docs neither promise nor
    // rule out StoreKit in a widget extension, RevenueCat says it works, and one
    // developer got empty answers in a keyboard extension. An empty answer is
    // `.unknown` here, so the worst case is a widget that never pauses. Test
    // this before turning on `WidgetAccessRule.isEnforced`.
    // ponytail: treats every StoreKit product as premium. The store has only
    // the premium subscription group and lifetime product; filter by product
    // identifiers before adding any other product.
    private static func readStore() async -> StoreAccess {
        // Includes lifetime purchases and Apple's billing grace period.
        var paid: [StoreAccess] = []
        for await result in Transaction.currentEntitlements {
            guard case let .verified(transaction) = result else { return .unknown }
            paid.append(.entitled(until: transaction.expirationDate))
        }
        if !paid.isEmpty { return .combined(paid) }

        var found: [StoreAccess] = []
        var groupIDs: Set<String> = []
        for await result in Transaction.all {
            guard case let .verified(transaction) = result else { return .unknown }
            if let id = transaction.subscriptionGroupID {
                groupIDs.insert(id)
            } else if transaction.productType == .nonConsumable {
                // Lifetime. Not refunded and yet not entitled makes no sense.
                found.append(transaction.revocationDate.map(StoreAccess.revoked) ?? .unknown)
            }
        }
        for id in groupIDs {
            // They subscribed in this group, so no status is no answer.
            guard let statuses = try? await Product.SubscriptionInfo.status(for: id), !statuses.isEmpty
            else { return .unknown }
            found += statuses.map(access)
        }
        return .combined(found)
    }

    private static func access(_ status: Product.SubscriptionInfo.Status) -> StoreAccess {
        guard case let .verified(transaction) = status.transaction,
              case let .verified(renewal) = status.renewalInfo
        else { return .unknown }
        let state: StoreAccess.Renewal = switch status.state {
        case .subscribed, .inGracePeriod: .paid
        case .inBillingRetryPeriod: .retrying
        case .expired: .expired
        case .revoked: .revoked
        default: .other
        }
        return .subscription(
            state, endsAt: transaction.expirationDate, graceEndsAt: renewal.gracePeriodExpirationDate,
            revokedAt: transaction.revocationDate, hasEndReason: renewal.expirationReason != nil
        )
    }
}
