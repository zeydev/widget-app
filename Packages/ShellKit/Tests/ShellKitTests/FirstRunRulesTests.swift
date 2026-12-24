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

    func testThreeChangesAreFree() {
        XCTAssertFalse(FirstRunRules.changeNeedsPlan(changes: 2, isPremium: false))
        XCTAssertTrue(FirstRunRules.changeNeedsPlan(changes: 3, isPremium: false))
        XCTAssertFalse(FirstRunRules.changeNeedsPlan(changes: 30, isPremium: true))
    }

    func testLibraryLocksOnlyOnAClearNo() {
        XCTAssertTrue(FirstRunRules.libraryNeedsPlan(isConfigured: true, hasLoaded: true, isPremium: false))
        XCTAssertFalse(FirstRunRules.libraryNeedsPlan(isConfigured: true, hasLoaded: false, isPremium: false))
        XCTAssertFalse(FirstRunRules.libraryNeedsPlan(isConfigured: true, hasLoaded: true, isPremium: true))
        XCTAssertFalse(FirstRunRules.libraryNeedsPlan(isConfigured: false, hasLoaded: true, isPremium: false))
    }
}
