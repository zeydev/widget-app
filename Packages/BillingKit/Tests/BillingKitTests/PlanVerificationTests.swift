import Foundation
import XCTest
@testable import BillingKit

@MainActor
final class PlanVerificationTests: XCTestCase {
    /// Holds an async step until the test lets it finish.
    @MainActor
    private final class Gate {
        private var isOpen = false
        private var waiters: [CheckedContinuation<Void, Never>] = []

        func wait() async {
            if isOpen { return }
            await withCheckedContinuation { waiters.append($0) }
        }

        func open() {
            isOpen = true
            waiters.forEach { $0.resume() }
            waiters = []
        }
    }

    /// Stands for what the store client remembers between calls.
    @MainActor
    private final class Store {
        var isIdentified = false
        var newerCheck: Task<Void, Never>?
    }

    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func check(_ verification: PlanVerification, isFresh: Bool) async {
        await verification.check(prepare: {}, refresh: { isFresh })
    }

    func testAColdLaunchAsksOnlyAfterTheUserIsKnown() async {
        let verification = PlanVerification()
        XCTAssertEqual(verification.phase, .checking)
        let store = Store()
        // Like the store: no answer before it knows the user.
        await verification.check(prepare: { store.isIdentified = true }, refresh: { store.isIdentified })
        XCTAssertEqual(verification.phase, .confirmed)
    }

    func testACheckThatStartedTooEarlyCannotHideTheNextOne() async {
        let verification = PlanVerification()
        let gate = Gate()
        let started = Gate()
        let early = Task { @MainActor in
            await verification.check(
                prepare: {
                    started.open()
                    await gate.wait()
                },
                refresh: { false }
            )
        }
        await started.wait()
        await check(verification, isFresh: true)
        gate.open()
        await early.value
        XCTAssertEqual(verification.phase, .confirmed)
    }

    func testAnEarlyFailureWaitsForTheNewerCheck() async {
        let verification = PlanVerification()
        let gate = Gate()
        let started = Gate()
        let store = Store()
        // The newer check starts while the early one is still running.
        await verification.check(
            prepare: {
                store.newerCheck = Task { @MainActor in
                    await verification.check(
                        prepare: {
                            started.open()
                            await gate.wait()
                        },
                        refresh: { true }
                    )
                }
                await started.wait()
            },
            refresh: { false }
        )
        XCTAssertEqual(verification.phase, .checking)
        gate.open()
        await store.newerCheck?.value
        XCTAssertEqual(verification.phase, .confirmed)
    }

    func testReturningOfflineHoldsBackWhatWasConfirmed() async {
        let verification = PlanVerification()
        await check(verification, isFresh: true)
        verification.invalidate()
        XCTAssertEqual(verification.phase, .checking)
        await check(verification, isFresh: false)
        XCTAssertEqual(verification.phase, .failed)
    }

    func testAnAnswerFromBeforeTheBackgroundConfirmsNothing() async {
        let verification = PlanVerification()
        await verification.check(prepare: { verification.invalidate() }, refresh: { true })
        XCTAssertEqual(verification.phase, .checking)
    }

    func testAFailedRecheckInTheSameVisitKeepsTheConfirmedAnswer() async {
        let verification = PlanVerification()
        await check(verification, isFresh: true)
        await check(verification, isFresh: false)
        XCTAssertEqual(verification.phase, .confirmed)
    }

    func testOnlyANewerAnswerRecoversFromAFailedCheck() async {
        let verification = PlanVerification()
        verification.answered(at: start)
        await check(verification, isFresh: false)
        // The stored answer again.
        verification.answered(at: start)
        XCTAssertEqual(verification.phase, .failed)
        verification.answered(at: start.addingTimeInterval(1))
        XCTAssertEqual(verification.phase, .confirmed)
    }
}
