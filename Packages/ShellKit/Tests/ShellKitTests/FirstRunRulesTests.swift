import XCTest
@testable import ShellKit

final class FirstRunRulesTests: XCTestCase {
    func testStart() {
        XCTAssertEqual(FirstRunRules.start(hasDraft: false, isPremium: false), .intro)
        XCTAssertEqual(FirstRunRules.start(hasDraft: true, isPremium: false), .waiting)
        XCTAssertEqual(FirstRunRules.start(hasDraft: true, isPremium: true), .place)
        XCTAssertEqual(FirstRunRules.start(hasDraft: false, isPremium: true), .library)
        XCTAssertEqual(FirstRunRules.start(hasDraft: false, isPremium: true, isReplay: true), .intro)
    }

    func testBackInChatNeverOpensTheLibraryBeforeTheWidgetIsPaidFor() {
        XCTAssertEqual(FirstRunRules.chatExit(hasWidget: false, isSaved: false), .prompt)
        XCTAssertEqual(FirstRunRules.chatExit(hasWidget: true, isSaved: false), .stay)
        XCTAssertEqual(FirstRunRules.chatExit(hasWidget: true, isSaved: true), .library)
    }

    func testFirstWidgetAndThreeChangesAreFreeThenRequireAPlan() {
        for changes in 0...30 {
            XCTAssertEqual(FirstRunRules.changeNeedsPlan(changes: changes, isPremium: false), changes >= 3)
            XCTAssertFalse(FirstRunRules.changeNeedsPlan(changes: changes, isPremium: true))
        }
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
