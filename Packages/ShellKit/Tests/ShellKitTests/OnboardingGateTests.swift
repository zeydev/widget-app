import Foundation
import XCTest
@testable import ShellKit

final class OnboardingGateTests: XCTestCase {
    private let suite = "ShellKitTests.onboarding"
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        defaults = nil
        super.tearDown()
    }

    func testFreshInstallHasNotCompletedOnboardingOrDecided() {
        let gate = OnboardingGate(defaults: defaults)
        XCTAssertFalse(gate.hasCompleted)
        XCTAssertFalse(gate.hasDecision)
    }

    func testMarkCompletedPersistsAcrossGateInstances() {
        let gate = OnboardingGate(defaults: defaults)
        gate.markCompleted()
        XCTAssertTrue(gate.hasCompleted)
        XCTAssertTrue(gate.hasDecision)
        XCTAssertTrue(OnboardingGate(defaults: defaults).hasCompleted)
        XCTAssertEqual(defaults.string(forKey: OnboardingGate.key), "completed")
    }

    func testResetClearsCompletionAndStoresPendingReplay() {
        let gate = OnboardingGate(defaults: defaults)
        gate.markCompleted()
        gate.reset()
        XCTAssertFalse(gate.hasCompleted)
        XCTAssertTrue(gate.hasDecision)
        XCTAssertEqual(defaults.string(forKey: OnboardingGate.key), "pending")
    }

    func testMarkCompletedIsIdempotent() {
        let gate = OnboardingGate(defaults: defaults)
        gate.markCompleted()
        gate.markCompleted()
        XCTAssertTrue(gate.hasCompleted)
        gate.reset()
        XCTAssertFalse(gate.hasCompleted)
    }

    func testUnknownStoredValueReadsAsIncomplete() {
        defaults.set("unexpected", forKey: OnboardingGate.key)
        let gate = OnboardingGate(defaults: defaults)
        XCTAssertFalse(gate.hasCompleted)
        XCTAssertTrue(gate.hasDecision)
    }
}
