import XCTest
@testable import ShellKit

final class FirstRunRulesTests: XCTestCase {
    func testStart() {
        XCTAssertEqual(FirstRunRules.start(hasDraft: false, isPremium: false), .intro)
        XCTAssertEqual(FirstRunRules.start(hasDraft: true, isPremium: false), .waiting)
        XCTAssertEqual(FirstRunRules.start(hasDraft: true, isPremium: true), .place)
        XCTAssertEqual(FirstRunRules.start(hasDraft: false, isPremium: true), .intro)
    }

    func testBackInChatNeverOpensTheLibraryBeforeTheWidgetIsPaidFor() {
        XCTAssertEqual(FirstRunRules.chatExit(hasWidget: false, isSaved: false), .prompt)
        XCTAssertEqual(FirstRunRules.chatExit(hasWidget: true, isSaved: false), .stay)
        XCTAssertEqual(FirstRunRules.chatExit(hasWidget: true, isSaved: true), .library)
    }

    func testSimulatedOnboardingShowsItsPaywallAfterThreeChanges() {
        XCTAssertFalse(FirstRunRules.changeNeedsPlan(changes: 2, isPremium: false))
        XCTAssertTrue(FirstRunRules.changeNeedsPlan(changes: 3, isPremium: false))
        XCTAssertFalse(FirstRunRules.changeNeedsPlan(changes: 30, isPremium: true))
    }

    func testLibraryRequiresLoadedActivePlanAndValidConfiguration() {
        for configured in [false, true] {
            for loaded in [false, true] {
                for active in [false, true] {
                    XCTAssertEqual(FirstRunRules.libraryNeedsPlan(
                        isConfigured: configured, hasLoaded: loaded, isPremium: active
                    ), !(configured && loaded && active))
                }
            }
        }
    }
}
