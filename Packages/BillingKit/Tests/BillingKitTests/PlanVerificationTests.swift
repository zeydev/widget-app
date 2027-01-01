import XCTest
@testable import BillingKit

@MainActor
final class PlanVerificationTests: XCTestCase {
    private func confirmed() -> PlanVerification {
        let verification = PlanVerification()
        verification.confirm(verification.beginCheck())
        return verification
    }

    func testOnlyAnAnswerFromTheStoreConfirms() {
        let verification = PlanVerification()
        XCTAssertEqual(verification.phase, .checking)
        let check = verification.beginCheck()
        XCTAssertEqual(verification.phase, .checking)
        verification.confirm(check)
        XCTAssertEqual(verification.phase, .confirmed)
    }

    /// Offline at launch with no earlier plan, then a first purchase or restore.
    func testTheFirstPurchaseAfterAFailedCheckConfirms() {
        let verification = PlanVerification()
        verification.fail(verification.beginCheck())
        XCTAssertEqual(verification.phase, .failed)
        verification.confirm(verification.visit)
        XCTAssertEqual(verification.phase, .confirmed)
    }

    func testAFailedCheckCannotHideAPurchaseThatFinishedWhileItRan() {
        let verification = PlanVerification()
        let check = verification.beginCheck()
        verification.confirm(verification.visit)
        verification.fail(check)
        XCTAssertEqual(verification.phase, .confirmed)
    }

    func testNothingAskedForBeforeTheBackgroundCountsAfterIt() {
        let verification = PlanVerification()
        let oldPurchase = verification.visit
        let oldCheck = verification.beginCheck()
        verification.invalidate()
        verification.confirm(oldPurchase)
        verification.confirm(oldCheck)
        verification.fail(oldCheck)
        XCTAssertEqual(verification.phase, .checking)
        verification.confirm(verification.beginCheck())
        XCTAssertEqual(verification.phase, .confirmed)
    }

    func testReturningOfflineHoldsBackWhatWasConfirmed() {
        let verification = confirmed()
        verification.invalidate()
        XCTAssertEqual(verification.phase, .checking)
        verification.fail(verification.beginCheck())
        XCTAssertEqual(verification.phase, .failed)
    }

    /// A cold launch: the first check runs before the user is known.
    func testACheckThatStartedTooEarlyLeavesTheResultToTheNextOne() {
        let verification = PlanVerification()
        let early = verification.beginCheck()
        let next = verification.beginCheck()
        verification.fail(early)
        XCTAssertEqual(verification.phase, .checking)
        verification.confirm(next)
        XCTAssertEqual(verification.phase, .confirmed)
        verification.fail(early)
        XCTAssertEqual(verification.phase, .confirmed)
    }

    func testAFailedRecheckInTheSameVisitKeepsTheConfirmedAnswer() {
        let verification = confirmed()
        verification.fail(verification.beginCheck())
        XCTAssertEqual(verification.phase, .confirmed)
    }
}
