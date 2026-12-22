import Foundation
import XCTest
@testable import SharedStore

/// `FeedStore.parsePushedValue` is the one parser behind the
/// `sill://feed` URL handler and the Update Sill Widget intent.
final class FeedPushParsingTests: XCTestCase {
    func testJSONObjectPushesWhole() {
        XCTAssertEqual(
            FeedStore.parsePushedValue(#"{"temp": 21}"#),
            .object(["temp": .number(21)])
        )
    }

    func testJSONArrayPushesWhole() {
        XCTAssertEqual(
            FeedStore.parsePushedValue(#"["a", "b"]"#),
            .array([.string("a"), .string("b")])
        )
    }

    func testBareNumberParsesAsNumber() {
        XCTAssertEqual(FeedStore.parsePushedValue("42.5"), .number(42.5))
    }

    func testPlainTextFallsBackToString() {
        XCTAssertEqual(FeedStore.parsePushedValue("hello there"), .string("hello there"))
        XCTAssertEqual(FeedStore.parsePushedValue("{not json"), .string("{not json"))
    }
}
