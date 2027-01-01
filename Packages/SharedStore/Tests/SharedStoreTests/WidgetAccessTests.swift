import Foundation
import XCTest
@testable import SharedStore

final class WidgetAccessTests: XCTestCase {
    private let end = Date(timeIntervalSince1970: 1_800_000_000)
    private func day(_ days: Double) -> Date { end.addingTimeInterval(days * 86_400) }
    private func active(until: Date?, checked: Double = -10) -> WidgetAccessRecord {
        WidgetAccessRecord(isActive: true, expiresAt: until, checkedAt: day(checked))
    }
    private func inactive(until: Date?, checked: Double) -> WidgetAccessRecord {
        WidgetAccessRecord(isActive: false, expiresAt: until, checkedAt: day(checked))
    }
    private func state(_ record: WidgetAccessRecord?, _ store: StoreAccess, on: Double) -> WidgetPauseState {
        WidgetAccessRule.state(record: record, store: store, now: day(on), isEnforced: true)
    }
    private func paused(_ record: WidgetAccessRecord?, _ store: StoreAccess, on: Double) -> Bool {
        state(record, store, on: on).isPaused
    }

    // MARK: The rule

    func testWidgetProtectionIsOnByDefault() {
        XCTAssertTrue(WidgetAccessRule.isEnforced)
        let state = WidgetAccessRule.state(record: inactive(until: end, checked: 90), store: .ended(end), now: day(90))
        XCTAssertTrue(state.isPaused)
    }

    func testMissingOrInactiveRevenueCatRecordAlwaysPauses() {
        for store in [StoreAccess.unknown, .ended(end), .revoked(end), .entitled(until: day(2)), .entitled(until: nil)] {
            XCTAssertTrue(paused(nil, store, on: 1))
            XCTAssertTrue(paused(inactive(until: nil, checked: 1), store, on: 1))
            XCTAssertTrue(paused(inactive(until: day(2), checked: 1), store, on: 1))
        }
    }

    func testOnlySillSubscriptionsCanExtendAnActiveGrant() {
        for id in ["monthly", "yearly"] {
            XCTAssertTrue(WidgetAccessRule.isSillSubscription(productID: id, groupID: "22761529"))
            XCTAssertFalse(WidgetAccessRule.isSillSubscription(productID: id, groupID: nil))
            XCTAssertFalse(WidgetAccessRule.isSillSubscription(productID: id, groupID: "another"))
        }
        for id in ["", "yearly.old", "lifetime", "unrelated"] {
            XCTAssertFalse(WidgetAccessRule.isSillSubscription(productID: id, groupID: "22761529"))
        }
    }

    func testTimelineStopsExactlyAtExpiryEvenIfRefreshIsDelayed() {
        let paid = state(active(until: end), .unknown, on: -1)
        XCTAssertTrue(paid.allowsDesign(at: end.addingTimeInterval(-1)))
        XCTAssertFalse(paid.allowsDesign(at: end))
        XCTAssertFalse(paid.allowsDesign(at: day(1)))
        XCTAssertFalse(state(nil, .unknown, on: 0).allowsDesign(at: end))
        XCTAssertTrue(state(active(until: nil), .unknown, on: 0).allowsDesign(at: day(1)))
    }

    func testPausesWhenAccessEndsAndNotBefore() {
        XCTAssertFalse(paused(active(until: end), .ended(end), on: -0.1))
        XCTAssertTrue(paused(active(until: end), .ended(end), on: 0))
    }

    func testAFailedPaymentKeepsRunningDuringApplesGracePeriod() {
        XCTAssertFalse(paused(active(until: end), .entitled(until: day(16)), on: 15))
        XCTAssertTrue(paused(active(until: end), .ended(day(16)), on: 16))
    }

    func testRenewingWithoutOpeningTheAppNeverPauses() {
        XCTAssertFalse(paused(active(until: end), .entitled(until: day(210)), on: 200))
        XCTAssertTrue(paused(inactive(until: end, checked: 10), .entitled(until: day(210)), on: 200))
    }

    func testAnOldDateNeedsAFreshRenewal() {
        XCTAssertFalse(paused(active(until: end), .unknown, on: -1))
        XCTAssertTrue(paused(active(until: end), .unknown, on: 0))
        XCTAssertTrue(paused(active(until: end), .entitled(until: end), on: 200))
        XCTAssertTrue(paused(active(until: end), .entitled(until: nil), on: 200))
    }

    func testEndedStorePeriodCannotExtendRevenueCat() {
        XCTAssertFalse(paused(active(until: day(30)), .ended(end), on: 20))
        XCTAssertTrue(paused(active(until: day(30)), .ended(end), on: 30))
        XCTAssertTrue(paused(active(until: end), .ended(day(30)), on: 29))
        XCTAssertTrue(paused(active(until: end), .ended(day(30)), on: 30))
    }

    func testARefundPausesBeforeThePaidPeriodEnds() {
        XCTAssertTrue(paused(active(until: day(300)), .revoked(end), on: 0))
        // Sill was opened before RevenueCat heard about the refund.
        XCTAssertTrue(paused(active(until: day(300), checked: 0.1), .revoked(end), on: 1))
        // Still active days later, so they have access another way.
        XCTAssertFalse(paused(active(until: day(300), checked: 2), .revoked(end), on: 10))
    }

    func testARefundedLifetimePurchasePausesWithoutOpeningTheApp() {
        XCTAssertTrue(paused(active(until: nil), .revoked(end), on: 0))
        XCTAssertTrue(paused(inactive(until: nil, checked: 5), .revoked(end), on: 5))
        XCTAssertFalse(paused(active(until: nil, checked: 2), .revoked(end), on: 10))
    }

    func testLifetimeNeedsAnActiveEntitlement() {
        for store in [StoreAccess.unknown, .ended(end), .entitled(until: nil)] {
            XCTAssertFalse(paused(active(until: nil), store, on: 900))
        }
        XCTAssertTrue(paused(inactive(until: nil, checked: 800), .unknown, on: 900))
    }

    func testAsksAgainWhenTheAnswerCanChange() {
        func again(_ store: StoreAccess, on: Double) -> Date? {
            state(active(until: end), store, on: on).checkAgainAt
        }
        func anHourAfter(_ days: Double) -> Date { day(days).addingTimeInterval(3600) }
        XCTAssertEqual(again(.unknown, on: -1), end)
        // Offline or timed out at expiry: ask again in an hour, not the
        // design's much later normal reload.
        XCTAssertEqual(again(.unknown, on: 1), anHourAfter(1))
        XCTAssertNil(state(active(until: nil), .unknown, on: 1).checkAgainAt)
        XCTAssertEqual(again(.ended(end), on: -1), end)
        XCTAssertEqual(again(.ended(end), on: 50), anHourAfter(50))
        // Renewed without opening Sill: the store's date counts, not the old one.
        XCTAssertEqual(again(.entitled(until: day(60)), on: 50), day(60))
        // A stale or missing StoreKit end date cannot keep a subscription alive.
        XCTAssertEqual(again(.entitled(until: end), on: 5), anHourAfter(5))
        XCTAssertEqual(again(.entitled(until: nil), on: 5), anHourAfter(5))
    }

    // MARK: Reading StoreKit

    func testReadsOneSubscription() {
        func read(_ renewal: StoreAccess.Renewal, grace: Date? = nil, revoked: Date? = nil, reason: Bool = false) -> StoreAccess {
            .subscription(renewal, endsAt: end, graceEndsAt: grace, revokedAt: revoked, hasEndReason: reason)
        }
        XCTAssertEqual(read(.paid), .entitled(until: end))
        XCTAssertEqual(read(.paid, grace: day(16)), .entitled(until: day(16)))
        XCTAssertEqual(read(.retrying), .ended(end))
        XCTAssertEqual(read(.retrying, grace: day(16)), .ended(day(16)))
        XCTAssertEqual(read(.expired, reason: true), .ended(end))
        XCTAssertEqual(read(.expired), .unknown, "Offline since the renewal")
        XCTAssertEqual(read(.revoked, revoked: day(-2)), .revoked(day(-2)))
        XCTAssertEqual(read(.revoked), .unknown)
        XCTAssertEqual(read(.other, reason: true), .unknown)
    }

    func testCombinesPurchases() {
        XCTAssertEqual(StoreAccess.combined([]), .unknown)
        XCTAssertEqual(StoreAccess.combined([.revoked(end), .unknown, .entitled(until: day(9))]), .entitled(until: day(9)))
        XCTAssertEqual(StoreAccess.combined([.entitled(until: day(9)), .entitled(until: nil)]), .entitled(until: nil))
        XCTAssertEqual(StoreAccess.combined([.entitled(until: day(9)), .entitled(until: day(3))]), .entitled(until: day(9)))
        // An old refund must not answer for a subscription StoreKit cannot read.
        XCTAssertEqual(StoreAccess.combined([.revoked(end), .unknown]), .unknown)
        XCTAssertEqual(StoreAccess.combined([.revoked(end), .ended(day(3))]), .ended(day(3)))
        XCTAssertEqual(StoreAccess.combined([.revoked(day(5)), .ended(day(3))]), .revoked(day(5)))
    }

    // MARK: Text and file

    func testTitleKeepsIsPausedWithALongName() {
        XCTAssertEqual(WidgetPauseText.title(name: " Rain "), "Rain is paused")
        XCTAssertEqual(WidgetPauseText.title(name: "Morning weather and bus", limit: 8), "Morning… is paused")
        XCTAssertEqual(WidgetPauseText.title(name: "  ", limit: 8), "This widget is paused")
    }

    func testStoreRoundTripAndUnreadableFile() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = WidgetAccessStore(directory: folder)
        XCTAssertNil(store.record)
        XCTAssertFalse(store.simulatesPause)

        XCTAssertTrue(try store.save(active(until: end)))
        // A new checkedAt can change the refund rule, so it reloads too.
        XCTAssertTrue(try store.save(active(until: end, checked: -9)))
        XCTAssertFalse(try store.save(active(until: end, checked: -9)))
        try store.setSimulatesPause(true)
        XCTAssertEqual(store.record, active(until: end, checked: -9))
        XCTAssertTrue(store.simulatesPause)
        XCTAssertTrue(try store.save(inactive(until: end, checked: 1)))
        XCTAssertFalse(try store.save(inactive(until: end, checked: 1)))
        XCTAssertTrue(store.simulatesPause)

        // There but unreadable: widgets pause and writes must not wipe the file.
        let blocked = folder.appendingPathComponent("blocked")
        try FileManager.default.createDirectory(
            at: blocked.appendingPathComponent("widget-access.json"), withIntermediateDirectories: true
        )
        let unreadable = WidgetAccessStore(directory: blocked)
        XCTAssertNil(unreadable.record)
        XCTAssertTrue(paused(unreadable.record, .unknown, on: 0))
        XCTAssertThrowsError(try unreadable.save(active(until: end)))
        XCTAssertThrowsError(try unreadable.setSimulatesPause(true))

        try Data("not json".utf8).write(to: store.fileURL)
        XCTAssertNil(store.record)
        XCTAssertTrue(paused(store.record, .entitled(until: day(2)), on: 1))
        XCTAssertFalse(store.simulatesPause)
        XCTAssertTrue(try store.save(active(until: end)))
    }
}
