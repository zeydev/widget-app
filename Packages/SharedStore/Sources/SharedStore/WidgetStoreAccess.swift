import Foundation
import StoreKit

extension WidgetAccessRule {
    /// WidgetKit, Shortcuts and interactive buttons run outside the app's
    /// billing session. Re-read after StoreKit returns in case the app signed out.
    public static func current(appGroup: String?) async -> WidgetPauseState {
        guard let snapshot = WidgetAccessStore(appGroup: appGroup),
              snapshot.record?.isActive == true else { return paused(now: .now) }
        let access = await storeAccess()
        return state(record: snapshot.record, store: access, now: .now)
    }

    /// The extension gets little time to run. A timeout cannot extend access
    /// beyond the last period RevenueCat confirmed.
    private static func storeAccess() async -> StoreAccess {
        // A task group would still wait for StoreKit if it ignores cancellation.
        let (answers, answer) = AsyncStream.makeStream(of: StoreAccess.self)
        let read = Task { _ = answer.yield(await readStore()) }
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

    // VERIFY: check renewal and refund delivery in a real widget extension.
    private static func readStore() async -> StoreAccess {
        guard let statuses = try? await Product.SubscriptionInfo.status(for: subscriptionGroupID)
        else { return .unknown }
        return .combined(statuses.compactMap(access))
    }

    private static func access(_ status: Product.SubscriptionInfo.Status) -> StoreAccess? {
        guard case let .verified(transaction) = status.transaction,
              case let .verified(renewal) = status.renewalInfo,
              isSillSubscription(productID: transaction.productID, groupID: transaction.subscriptionGroupID)
        else { return nil }
        if let revoked = transaction.revocationDate { return .revoked(revoked) }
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
