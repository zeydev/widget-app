import Foundation
import XCTest
@testable import WidgetCore

final class FeaturedPhotoTests: XCTestCase {
    func testFeaturingPhotoAddsRefToEveryLayout() throws {
        let design = try twoLayoutDesign()
        XCTAssertTrue(design.referencedAssetIDs.isEmpty)

        let featured = design.featuringPhoto(assetID: "photo-1")

        XCTAssertEqual(featured.referencedAssetIDs, ["photo-1"])
        XCTAssertEqual(Set(featured.layouts.keys), [.small, .medium])
        for size in [WidgetSize.small, .medium] {
            let root = try XCTUnwrap(featured.layout(for: size))
            guard case let .zstack(fields, _) = root else {
                XCTFail("Expected featured zstack root at \(size)")
                continue
            }
            guard fields.children.count == 2 else {
                XCTFail("Expected image plus original content at \(size)")
                continue
            }
            guard case let .image(imageFields, imageModifiers) = fields.children[0] else {
                XCTFail("Expected featured image first at \(size)")
                continue
            }
            XCTAssertEqual(imageFields.ref, "photo-1")
            XCTAssertNil(imageFields.asset)
            XCTAssertEqual(imageFields.contentMode, .fill)
            XCTAssertEqual(imageModifiers.frame?.maxWidth, DimensionLimit.infinity)
            XCTAssertEqual(imageModifiers.frame?.maxHeight, DimensionLimit.infinity)
        }
        // The original design is a value copy and stays unfeatured.
        XCTAssertTrue(design.referencedAssetIDs.isEmpty)
        XCTAssertEqual(Set(design.layouts.keys), [.small, .medium])
    }

    func testReferencedAssetIDsCollectsNestedOverlayAndForeachRefsAndExcludesAssets() throws {
        let design = try decode("""
        {
            "version": 1,
            "name": "Refs",
            "layouts": {
                "small": {
                    "type": "vstack",
                    "children": [
                        {
                            "type": "vstack",
                            "children": [
                                {"type": "image", "ref": "nested-ref", "contentMode": "fit"}
                            ]
                        },
                        {
                            "type": "text",
                            "value": "Hi",
                            "font": {"size": 12},
                            "overlay": {"type": "image", "ref": "overlay-ref", "contentMode": "fit"}
                        },
                        {
                            "type": "foreach",
                            "items": "data.items",
                            "child": {"type": "image", "ref": "foreach-ref", "contentMode": "fit"}
                        },
                        {"type": "image", "asset": "catalog-icon", "contentMode": "fit"}
                    ]
                }
            }
        }
        """)

        XCTAssertEqual(design.referencedAssetIDs, ["nested-ref", "overlay-ref", "foreach-ref"])
        XCTAssertFalse(design.referencedAssetIDs.contains("catalog-icon"))
    }

    func testRefeaturingReplacesRefWithoutDoubleWrapping() throws {
        let design = try twoLayoutDesign()
        let refeatured = design
            .featuringPhoto(assetID: "photo-1")
            .featuringPhoto(assetID: "photo-2")

        XCTAssertEqual(refeatured.referencedAssetIDs, ["photo-2"])
        for size in [WidgetSize.small, .medium] {
            let root = try XCTUnwrap(refeatured.layout(for: size))
            guard case let .zstack(fields, _) = root else {
                XCTFail("Expected featured zstack root at \(size)")
                continue
            }
            guard fields.children.count == 2 else {
                XCTFail("Expected exactly image plus original content at \(size)")
                continue
            }
            guard case let .image(imageFields, _) = fields.children[0] else {
                XCTFail("Expected featured image first at \(size)")
                continue
            }
            XCTAssertEqual(imageFields.ref, "photo-2")
            // The content child is the original vstack root, not another
            // featured zstack wrap.
            guard case .vstack(_, _) = fields.children[1] else {
                XCTFail("Expected original vstack content, not a double wrap, at \(size)")
                continue
            }
        }
    }

    func testFeaturingMovesRootBackgroundToNewRoot() throws {
        let design = try twoLayoutDesign()
        let featured = design.featuringPhoto(assetID: "photo-1")
        let expected: [WidgetSize: Fill] = [
            .small: .color("#112233"),
            .medium: .color("#445566"),
        ]

        for (size, fill) in expected {
            let originalRoot = try XCTUnwrap(design.layout(for: size))
            XCTAssertEqual(originalRoot.modifiers.background, fill)

            let featuredRoot = try XCTUnwrap(featured.layout(for: size))
            guard case let .zstack(fields, mods) = featuredRoot else {
                XCTFail("Expected featured zstack root at \(size)")
                continue
            }
            XCTAssertEqual(mods.background, fill)
            guard fields.children.count == 2 else {
                XCTFail("Expected image plus original content at \(size)")
                continue
            }
            XCTAssertNil(fields.children[1].modifiers.background)
        }

        // Other modifiers on the original root are kept on the content copy.
        let featuredSmall = try XCTUnwrap(featured.layout(for: .small))
        guard case let .zstack(fields, _) = featuredSmall else {
            return XCTFail("Expected featured zstack root at small")
        }
        XCTAssertEqual(fields.children[1].modifiers.padding, PaddingValue.all(8))
    }

    private func twoLayoutDesign() throws -> WidgetDesign {
        try decode("""
        {
            "version": 1,
            "name": "Two sizes",
            "layouts": {
                "small": {
                    "type": "vstack",
                    "background": "#112233",
                    "padding": 8,
                    "children": [
                        {"type": "text", "value": "Hi", "font": {"size": 14}}
                    ]
                },
                "medium": {
                    "type": "vstack",
                    "background": "#445566",
                    "children": [
                        {"type": "text", "value": "Hi", "font": {"size": 14}}
                    ]
                }
            }
        }
        """)
    }

    private func decode(_ json: String) throws -> WidgetDesign {
        try JSONDecoder().decode(WidgetDesign.self, from: Data(json.utf8))
    }
}
