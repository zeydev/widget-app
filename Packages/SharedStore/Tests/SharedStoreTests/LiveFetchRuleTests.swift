import Foundation
import XCTest
@testable import SharedStore

final class LiveFetchRuleTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func ago(_ minutes: Double) -> Date { now.addingTimeInterval(-minutes * 60) }

    func testDueOnceTheIntervalHasPassed() {
        func due(_ fetched: Date?, _ attempt: Date?, ok: Bool) -> Bool {
            LiveFetchRule.isDue(fetchedAt: fetched, lastAttemptAt: attempt, lastAttemptSucceeded: ok, minutes: 30, now: now)
        }
        XCTAssertTrue(due(nil, nil, ok: false))
        XCTAssertFalse(due(ago(29), ago(29), ok: true))
        XCTAssertTrue(due(ago(30), ago(30), ok: true))
        XCTAssertFalse(due(ago(90), ago(4), ok: false))
        XCTAssertTrue(due(ago(90), ago(6), ok: false))
    }

    func testTheNextRunIsTheDueTimeButNeverSoonerThanFifteenMinutes() {
        XCTAssertEqual(LiveFetchRule.nextRun(fetchedAt: now, minutes: 60, now: now), now.addingTimeInterval(3600))
        XCTAssertEqual(LiveFetchRule.nextRun(fetchedAt: ago(25), minutes: 30, now: now), now.addingTimeInterval(900))
        XCTAssertEqual(LiveFetchRule.nextRun(fetchedAt: ago(500), minutes: 30, now: now), now.addingTimeInterval(900))
    }
}
