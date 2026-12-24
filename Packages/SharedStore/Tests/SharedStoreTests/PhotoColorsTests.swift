import XCTest
@testable import SharedStore

final class PhotoColorsTests: XCTestCase {
    func testMostCommonFirstAndNearRepeatsSkipped() {
        let red: [UInt8] = [200, 10, 10, 255], nearRed: [UInt8] = [190, 20, 12, 255], blue: [UInt8] = [10, 10, 200, 255]
        let pixels = Array(repeating: red, count: 6) + Array(repeating: nearRed, count: 5) + Array(repeating: blue, count: 3)
        let colors = PhotoColors.common(in: pixels.flatMap { $0 }, limit: 5)
        XCTAssertEqual(colors.count, 2)
        XCTAssertEqual(colors.last, "#0A0AC8")
    }

    func testNotAPicture() {
        XCTAssertNil(PhotoColors.main(of: Data("plan".utf8)))
    }
}
