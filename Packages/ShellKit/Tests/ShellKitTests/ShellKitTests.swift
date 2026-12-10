import Foundation
import XCTest
@testable import ShellKit

final class ConsentGateTests: XCTestCase {
    private let suite = "ShellKitTests.consent"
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

    func testNewUserHasNotAccepted() {
        XCTAssertFalse(ConsentGate(defaults: defaults).hasAccepted)
    }

    func testAcceptPersistsTheCurrentVersion() {
        let gate = ConsentGate(defaults: defaults)
        gate.accept()
        XCTAssertTrue(gate.hasAccepted)
        XCTAssertTrue(ConsentGate(defaults: defaults).hasAccepted)
    }

    func testAnOlderVersionDoesNotCount() {
        defaults.set("0", forKey: "legalConsentVersion")
        XCTAssertFalse(ConsentGate(defaults: defaults).hasAccepted)
    }

    func testResetClearsAcceptance() {
        let gate = ConsentGate(defaults: defaults)
        gate.accept()
        gate.reset()
        XCTAssertFalse(gate.hasAccepted)
    }
}

final class WhatsNewGateTests: XCTestCase {
    private let suite = "ShellKitTests.whatsnew"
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

    func testFirstLaunchIsSilent() {
        XCTAssertFalse(WhatsNewGate.shouldShow(current: "1.0", defaults: defaults))
    }

    func testTheSameVersionStaysSilent() {
        WhatsNewGate.markSeen("1.0", defaults: defaults)
        XCTAssertFalse(WhatsNewGate.shouldShow(current: "1.0", defaults: defaults))
    }

    func testANewVersionShows() {
        WhatsNewGate.markSeen("1.0", defaults: defaults)
        XCTAssertTrue(WhatsNewGate.shouldShow(current: "1.1", defaults: defaults))
    }

    func testResetReplaysTheSameVersion() {
        WhatsNewGate.markSeen("1.0", defaults: defaults)
        WhatsNewGate.reset(defaults: defaults)
        XCTAssertTrue(WhatsNewGate.shouldShow(current: "1.0", defaults: defaults))
    }

    func testAnEmptyVersionNeverShows() {
        XCTAssertFalse(WhatsNewGate.shouldShow(current: "", defaults: defaults))
        WhatsNewGate.markSeen("", defaults: defaults)
        XCTAssertNil(defaults.string(forKey: WhatsNewGate.key))
    }
}

@MainActor
final class RouterTests: XCTestCase {
    func testWidgetLinkSelectsTheLibrary() {
        let url = URL(string: "sill://library")!
        XCTAssertEqual(Router.route(for: url, scheme: "sill"), .library)
    }

    func testPaywallHasTwoAliases() {
        XCTAssertEqual(Router.route(for: URL(string: "sill://paywall")!, scheme: "sill"), .paywall)
        XCTAssertEqual(Router.route(for: URL(string: "sill://premium")!, scheme: "sill"), .paywall)
    }

    func testSchemeAndHostAreCaseInsensitive() {
        let url = URL(string: "MYAPP://Paywall")!
        XCTAssertEqual(Router.route(for: url, scheme: "sill"), .paywall)
    }

    func testAuthCallbackIsNotARoute() {
        let url = URL(string: "sill://auth/callback?code=one")!
        XCTAssertNil(Router.route(for: url, scheme: "sill"))
    }

    func testAnotherSchemeIsNotARoute() {
        XCTAssertNil(Router.route(for: URL(string: "other://paywall")!, scheme: "sill"))
    }

    func testHandleUpdatesStateAndReportsOwnership() {
        let router = Router()
        XCTAssertTrue(router.handle(URL(string: "sill://paywall")!, scheme: "sill"))
        XCTAssertTrue(router.showsPaywall)
        XCTAssertTrue(router.handle(URL(string: "sill://library")!, scheme: "sill"))
        XCTAssertEqual(router.tab, 0)
        XCTAssertFalse(router.handle(URL(string: "other://paywall")!, scheme: "sill"))
    }
}
