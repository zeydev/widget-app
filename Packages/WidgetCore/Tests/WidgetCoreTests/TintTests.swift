import XCTest
@testable import WidgetCore

final class TintTests: XCTestCase {
    private func rgb(_ hex: UInt32, _ alpha: Double = 1) -> RGBA {
        RGBA(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, alpha: alpha)
    }

    func testFilledPartStandsOutFromItsTrack() {
        // ground, track, fill
        let bars: [(UInt32, UInt32, UInt32)] = [
            (0x000000, 0x2C2C2E, 0xFF9F0A), (0x1C1C1E, 0x3A3A3C, 0x34C759), (0xFFFFFF, 0xE5E5EA, 0x007AFF),
            (0xFFFFFF, 0xE5E5EA, 0xFFCC00), (0x0B1F2E, 0x1D3A50, 0x5AC8FA),
        ]
        for (ground, track, fill) in bars {
            let tint = Tint(ground: rgb(ground))
            XCTAssertGreaterThan(tint.opacity(of: rgb(fill)), 2 * tint.opacity(of: rgb(track)), "\(String(ground, radix: 16))")
        }
    }

    func testGroundUnderWordsStaysFaintButKeepsItsOrder() {
        let tint = Tint(ground: rgb(0x000000), covered: true)
        XCTAssertLessThanOrEqual(tint.opacity(of: rgb(0xFFFFFF)), 0.35)
        XCTAssertGreaterThan(tint.opacity(of: rgb(0xFF9F0A)), tint.opacity(of: rgb(0x2C2C2E)))
    }

    func testBrightTrackUnderAStrongFillGoesFaint() {
        let track = Tint(ground: rgb(0x000000), layered: true).opacity(of: rgb(0xFFFFFF))
        XCTAssertLessThanOrEqual(track, 0.4)
        XCTAssertGreaterThan(Tint(ground: rgb(0x000000)).opacity(of: rgb(0xFF9F0A)), 2 * track)
    }

    func testFirstFillIsFoundThroughARow() {
        let fill = Node.shape(ShapeFields(shape: .capsule, fill: .color("accent")), Modifiers())
        let spacer = Node.spacer(SpacerFields(), Modifiers())
        XCTAssertEqual(Node.hstack(HStackFields(children: [spacer, fill]), Modifiers()).firstFill, .color("accent"))
        XCTAssertNil(spacer.firstFill)
    }

    func testOwnOpacityIsTheMost() {
        let tint = Tint(ground: rgb(0x000000))
        XCTAssertEqual(tint.opacity(of: rgb(0xFFFFFF, 0)), 0)
        XCTAssertEqual(tint.opacity(of: rgb(0xFFFFFF, 0.13)), 0.13)
        XCTAssertEqual(tint.opacity(of: rgb(0x000000), atLeast: 0.35), 0.35)
    }

    func testSeeThroughColourMixesWithItsGround() {
        XCTAssertEqual(rgb(0xFFFFFF, 0.5).over(rgb(0x000000)), RGBA(red: 0.5, green: 0.5, blue: 0.5))
    }

    func testContentIsFoundInsideStacksAndOverlays() {
        let shape = Node.shape(ShapeFields(shape: .rect), Modifiers())
        let spacer = Node.spacer(SpacerFields(), Modifiers())
        let symbol = Node.symbol(SymbolFields(name: "star"), Modifiers())
        XCTAssertFalse(Node.hstack(HStackFields(children: [shape, spacer]), Modifiers()).holdsContent)
        XCTAssertTrue(Node.hstack(HStackFields(children: [shape, symbol]), Modifiers()).holdsContent)
        XCTAssertTrue(Node.shape(ShapeFields(shape: .rect), Modifiers(overlay: symbol)).holdsContent)
    }
}
