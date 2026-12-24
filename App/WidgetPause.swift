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
        else { return .running }
        return WidgetAccessRule.state(record: record, store: await storeAccess(), now: now)
    }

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
    private static func readStore() async -> StoreAccess {
        // Includes lifetime purchases and Apple's billing grace period.
        for await result in Transaction.currentEntitlements {
            guard case .verified = result else { return .unknown }
            return .entitled
        }

        var groupIDs: Set<String> = []
        var latest: (date: Date, access: StoreAccess)?
        for await result in Transaction.all {
            guard case let .verified(transaction) = result else { return .unknown }
            if let id = transaction.subscriptionGroupID {
                groupIDs.insert(id)
            } else if let date = transaction.revocationDate, latest.map({ date > $0.date }) ?? true {
                latest = (date, .revoked(date))  // a refunded lifetime purchase
            }
        }

        for id in groupIDs {
            guard let statuses = try? await Product.SubscriptionInfo.status(for: id) else { return .unknown }
            for status in statuses {
                guard case let .verified(transaction) = status.transaction,
                      case let .verified(renewal) = status.renewalInfo
                else { return .unknown }
                let found: (date: Date, access: StoreAccess)
                switch status.state {
                case .subscribed, .inGracePeriod:
                    return .entitled
                case .revoked:
                    guard let date = transaction.revocationDate else { return .unknown }
                    found = (date, .revoked(date))
                case .expired, .inBillingRetryPeriod:
                    // No reason means this phone only knows an old period that
                    // has run out, for example offline since the renewal.
                    guard renewal.expirationReason != nil || status.state == .inBillingRetryPeriod,
                          let end = transaction.expirationDate
                    else { return .unknown }
                    let date = max(end, renewal.gracePeriodExpirationDate ?? end)
                    found = (date, .ended(date))
                default:
                    return .unknown
                }
                if latest.map({ found.date > $0.date }) ?? true { latest = found }
            }
        }
        return latest?.access ?? .unknown
    }
}
