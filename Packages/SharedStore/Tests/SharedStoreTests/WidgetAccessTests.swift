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
    private func paused(_ record: WidgetAccessRecord?, _ store: StoreAccess, on: Double) -> Bool {
        WidgetAccessRule.state(record: record, store: store, now: day(on), isEnforced: true).isPaused
    }

    func testNothingPausesWhileTheSwitchIsOff() {
        XCTAssertFalse(WidgetAccessRule.isEnforced, "Turn this on only when the paywall is live.")
        let state = WidgetAccessRule.state(record: inactive(until: end, checked: 90), store: .ended(end), now: day(90))
        XCTAssertEqual(state, .running)
    }

    func testMissingInformationNeverPauses() {
        for store in [StoreAccess.unknown, .ended(end), .revoked(end), .entitled] {
            XCTAssertFalse(paused(nil, store, on: 400))
        }
    }

    func testPausesWhenAccessEndsAndNotBefore() {
        XCTAssertFalse(paused(active(until: end), .ended(end), on: -0.1))
        XCTAssertTrue(paused(active(until: end), .ended(end), on: 0))
    }

    func testAFailedPaymentKeepsRunningDuringApplesGracePeriod() {
        // StoreKit reports the grace period as entitled, then ends it on day 16.
        XCTAssertFalse(paused(active(until: end), .entitled, on: 15))
        XCTAssertTrue(paused(active(until: end), .ended(day(16)), on: 16))
    }

    func testRenewingWithoutOpeningTheAppNeverPauses() {
        XCTAssertFalse(paused(active(until: end), .entitled, on: 200))
        XCTAssertFalse(paused(inactive(until: end, checked: 10), .entitled, on: 200))
    }

    func testAnOldDateWithNoStoreAnswerNeverPauses() {
        XCTAssertFalse(paused(active(until: end), .unknown, on: 200))
        // Paid again in the App Store after Sill last saw "not active".
        XCTAssertFalse(paused(inactive(until: end, checked: 4), .unknown, on: 200))
    }

    func testAStaleStoreAnswerDoesNotBeatALaterPeriodRevenueCatKnows() {
        XCTAssertFalse(paused(active(until: day(30)), .ended(end), on: 20))
        XCTAssertTrue(paused(active(until: day(30)), .ended(end), on: 30))
    }

    func testAStoreRenewalThatEndedLaterCountsFromTheLaterDate() {
        XCTAssertFalse(paused(active(until: end), .ended(day(30)), on: 29))
        XCTAssertTrue(paused(active(until: end), .ended(day(30)), on: 30))
    }

    func testARefundPausesBeforeThePaidPeriodEnds() {
        let yearly = active(until: day(300), checked: -10)
        XCTAssertTrue(paused(yearly, .revoked(end), on: 0))
        // Bought again after the refund.
        XCTAssertFalse(paused(active(until: day(300), checked: 1), .revoked(end), on: 10))
    }

    func testLifetimeAndNeverSubscribedNeverPause() {
        for store in [StoreAccess.unknown, .ended(end), .revoked(end), .entitled] {
            XCTAssertFalse(paused(active(until: nil), store, on: 900))
            XCTAssertFalse(paused(inactive(until: nil, checked: 800), store, on: 900))
        }
    }

    func testARefundedLifetimePurchaseIsDatedWhenFirstSeen() {
        let lost = WidgetAccessRecord.next(after: active(until: nil), answer: inactive(until: nil, checked: 5))
        XCTAssertEqual(lost.expiresAt, day(5))
        let later = WidgetAccessRecord.next(after: lost, answer: inactive(until: nil, checked: 9))
        XCTAssertEqual(later.expiresAt, day(5))
        XCTAssertTrue(paused(later, .revoked(day(4)), on: 9))
        XCTAssertNil(WidgetAccessRecord.next(after: nil, answer: inactive(until: nil, checked: 5)).expiresAt)
    }

    func testAsksAgainWhenThePauseIsDueAndHourlyOncePaused() {
        func again(_ store: StoreAccess, on: Double) -> Date? {
            WidgetAccessRule.state(record: active(until: end), store: store, now: day(on), isEnforced: true).checkAgainAt
        }
        XCTAssertEqual(again(.entitled, on: -1), end)
        XCTAssertEqual(again(.ended(end), on: -1), end)
        XCTAssertNil(again(.entitled, on: 50))
        XCTAssertEqual(again(.ended(end), on: 50), day(50).addingTimeInterval(3600))
    }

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
        XCTAssertFalse(try store.save(active(until: end, checked: -9)))
        try store.setSimulatesPause(true)
        XCTAssertEqual(store.record, active(until: end, checked: -9))
        XCTAssertTrue(store.simulatesPause)
        XCTAssertTrue(try store.save(inactive(until: end, checked: 1)))
        XCTAssertFalse(try store.save(inactive(until: end, checked: 4)))
        XCTAssertTrue(store.simulatesPause)

        try Data("not json".utf8).write(to: store.fileURL)
        XCTAssertNil(store.record)
        XCTAssertFalse(store.simulatesPause)
    }
}
