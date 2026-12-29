import Foundation
import SwiftUI
import UIKit
import XCTest
@testable import WidgetCore

/// Lock Screen layouts that Sill designs, beside the automatic summary that
/// LockScreenTests covers.
final class LockScreenDesignTests: XCTestCase {
    private func decode(_ json: String) throws -> WidgetDesign {
        try JSONDecoder().decode(WidgetDesign.self, from: Data(json.utf8))
    }

    private let shapes = """
    "rectangular":{"type":"text","value":"12 days","color":"primary","font":{"size":30}},
    "circular":{"type":"text","value":"12","color":"primary","font":{"size":28},"background":"backdrop"}
    """

    private func home() throws -> WidgetDesign {
        try decode("""
        {"version":1,"name":"Trip","palette":{"primary":"#FF0000"},
         "layouts":{"small":{"type":"text","value":"12","color":"primary","font":{"size":60}}}}
        """)
    }

    private func designed() throws -> WidgetDesign {
        var design = try home()
        design.layouts.merge(try decode(#"{"version":1,"name":"x","layouts":{\#(shapes)}}"#).layouts) { _, new in new }
        return design
    }

    func testLayoutsRoundTripAndCanStandAlone() throws {
        let design = try designed()
        XCTAssertEqual(try JSONDecoder().decode(WidgetDesign.self, from: JSONEncoder().encode(design)), design)
        XCTAssertTrue(design.hasLockScreenLayout)
        XCTAssertFalse(try home().hasLockScreenLayout)
        let only = try decode(#"{"version":1,"name":"Only","layouts":{\#(shapes)}}"#)
        for family in LockScreenFamily.allCases { XCTAssertTrue(only.supports(family)) }
        XCTAssertEqual(WidgetSize.home + WidgetSize.lockScreen, WidgetSize.allCases)
    }

    func testOnlyThreeStrengthsAndNeverThePalette() throws {
        for ink in [LockScreenInk.vibrant, .preview] {
            var resolver = ColorResolver(design: try home(), colorScheme: .dark)
            resolver.ink = ink
            XCTAssertEqual(resolver.color("primary"), resolver.parseHex("#FFFFFF"))
            XCTAssertEqual(resolver.color("secondary"), resolver.parseHex(ink == .vibrant ? "#B3B3B3" : "#FFFFFFB3"))
            XCTAssertEqual(resolver.color("faint"), resolver.parseHex(ink == .vibrant ? "#595959" : "#FFFFFF52"))
        }
    }

    @MainActor
    func testTheDesignedLayoutReplacesTheAutomaticOne() throws {
        @MainActor func picture(_ design: WidgetDesign, _ family: LockScreenFamily) throws -> Data {
            let view = WidgetView(design: design, size: .small, now: .now, timeZone: .current, colorScheme: .light)
                .lockScreen(family)
                .frame(width: family.size.referenceWidth, height: family.size.referenceHeight)
                .background(LockScreenWallpaper(.busy))
            return try XCTUnwrap(ImageRenderer(content: view).uiImage?.pngData())
        }
        for family in LockScreenFamily.allCases {
            XCTAssertNotEqual(try picture(designed(), family), try picture(home(), family))
        }
    }

    func testRequestsThatNeedADesignReachSill() throws {
        var state = WidgetChatState(original: try home())
        for prompt in ["Make a Lock Screen version", "lock screen version with the temperature as a curve",
                       "Lock Screen: temperature in the circle, icon in the rectangle", "add a circular lock screen widget"] {
            XCTAssertFalse(state.applyLockScreenEdit(prompt, canDesign: true), prompt)
        }
        XCTAssertTrue(state.turns.isEmpty)
        // A plain choice and a shape Sill cannot make are still answered on the phone.
        XCTAssertTrue(state.applyLockScreenEdit("On the Lock Screen just show the value", canDesign: true))
        XCTAssertEqual(state.design?.lockScreen, [.rectangular: .value, .circular: .value])
        XCTAssertTrue(state.applyLockScreenEdit("Make an inline Lock Screen widget", canDesign: true))
        XCTAssertEqual(state.changes, 1)
    }

    func testAutomaticComesBackAndCanBeUndone() throws {
        let original = try designed()
        var state = WidgetChatState(original: original)
        XCTAssertFalse(state.applyLockScreenEdit("On the Lock Screen just show the value", canDesign: true))
        XCTAssertTrue(state.applyLockScreenEdit("Reset the circular Lock Screen to automatic", canDesign: true))
        XCTAssertEqual(state.settledSizes, [.small, .rectangular])
        XCTAssertTrue(state.undo("undo"))
        XCTAssertEqual(state.design, original)
        XCTAssertTrue(state.applyLockScreenEdit("Remove the Lock Screen version", canDesign: true))
        XCTAssertEqual(state.design, try home())

        let only = try decode(#"{"version":1,"name":"Only","layouts":{\#(shapes)}}"#)
        state = WidgetChatState(original: only)
        XCTAssertTrue(state.applyLockScreenEdit("Remove the Lock Screen version", canDesign: true))
        XCTAssertEqual(state.design, only)
        XCTAssertFalse(state.canSave)
    }

    func testANewVersionIsShownAndUndoRemovesIt() throws {
        let original = try home()
        var state = WidgetChatState(original: original)
        let turn = try XCTUnwrap(state.send("Make a Lock Screen version"))
        state.begin(turn)
        XCTAssertTrue(state.complete(turn.id, result: .init(design: try designed(), reply: "Done")))
        XCTAssertEqual(state.previewSize(initial: .small), .rectangular)
        XCTAssertEqual(state.design?.layouts[.small], original.layouts[.small])
        XCTAssertEqual(state.changes, 1)
        XCTAssertTrue(state.undo("undo"))
        XCTAssertEqual(state.design, original)
        XCTAssertEqual(
            LocalBridgeGenerationService.sizeReply(existing: original, design: try designed(), prompt: "Make a Lock Screen version"),
            "I designed both Lock Screen shapes. Open the preview to see how it looks."
        )
    }

    func testAPhotoNeverGoesBehindALockScreenLayout() throws {
        let design = try designed(), photo = design.featuringPhoto(assetID: "photo")
        XCTAssertNotEqual(photo.layouts[.small], design.layouts[.small])
        for size in WidgetSize.lockScreen { XCTAssertEqual(photo.layouts[size], design.layouts[size]) }
    }
}
