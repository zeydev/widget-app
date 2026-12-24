import XCTest
@testable import WidgetCore

final class AttachedPictureTests: XCTestCase {
    private func design(bindings: String = "") throws -> WidgetDesign {
        let json = #"{"version":1,"name":"P",\#(bindings)"layouts":{"small":{"type":"zstack","children":[{"type":"image","ref":"attached","contentMode":"fill"},{"type":"text","value":"say \"ref\":\"attached\"","font":{"size":12}}]}}}"#
        return try JSONDecoder().decode(WidgetDesign.self, from: Data(json.utf8))
    }

    func testAttachmentGoesWhereTheGeneratorPutIt() throws {
        let placed = try design().placingAttachment(assetID: "abc-1")
        XCTAssertEqual(placed.referencedAssetIDs, ["abc-1"])
        XCTAssertTrue(String(decoding: try JSONEncoder().encode(placed), as: UTF8.self).contains(#"say \"ref\":\"attached\""#))
    }

    func testLibraryPhotoNeedsItsBinding() throws {
        XCTAssertEqual(try design().featuringPhotoData(assetID: "lib").referencedAssetIDs, ["attached"])
        let daily = try design(bindings: #""bindings":{"photos":{"mode":"random"}},"#)
        XCTAssertEqual(daily.featuringPhotoData(assetID: "lib").referencedAssetIDs, ["lib"])
    }
}
