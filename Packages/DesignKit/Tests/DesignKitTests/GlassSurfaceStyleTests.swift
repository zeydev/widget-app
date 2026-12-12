import DesignKit
import XCTest

final class GlassSurfaceStyleTests: XCTestCase {

    private struct DecisionCase {
        let interactive: Bool
        let clear: Bool
        let tint: Bool
        let expected: GlassSurfaceStyle
    }

    // Full decision table, part 1: Reduce Transparency on. Every other
    // input is swept (2^4 = 16 combinations); the opaque surface must win
    // whether glass is available or not.
    func testReduceTransparencyAlwaysResolvesToOpaqueSurface() {
        for isGlassAvailable in [false, true] {
            for interactive in [false, true] {
                for clear in [false, true] {
                    for tint in [false, true] {
                        XCTAssertEqual(
                            GlassSurfaceStyle.resolve(
                                reduceTransparency: true,
                                isGlassAvailable: isGlassAvailable,
                                interactive: interactive,
                                clear: clear,
                                tint: tint
                            ),
                            .opaqueSurface,
                            "glass=\(isGlassAvailable) interactive=\(interactive) clear=\(clear) tint=\(tint)"
                        )
                    }
                }
            }
        }
    }

    // Full decision table, part 2: Reduce Transparency off, glass available.
    // All 8 interactive/clear/tint combinations. Interactive beats clear;
    // clear beats tint. This is the pre-existing iOS 26 rendering order.
    func testGlassAvailableDecisionTable() {
        let cases: [DecisionCase] = [
            DecisionCase(interactive: false, clear: false, tint: false, expected: .glass),
            DecisionCase(interactive: false, clear: false, tint: true, expected: .glassTinted),
            DecisionCase(interactive: false, clear: true, tint: false, expected: .glassClear),
            DecisionCase(interactive: false, clear: true, tint: true, expected: .glassClear),
            DecisionCase(interactive: true, clear: false, tint: false, expected: .glassInteractive),
            DecisionCase(interactive: true, clear: false, tint: true, expected: .glassInteractiveTinted),
            DecisionCase(interactive: true, clear: true, tint: false, expected: .glassInteractive),
            DecisionCase(interactive: true, clear: true, tint: true, expected: .glassInteractiveTinted),
        ]
        for testCase in cases {
            XCTAssertEqual(
                GlassSurfaceStyle.resolve(
                    reduceTransparency: false,
                    isGlassAvailable: true,
                    interactive: testCase.interactive,
                    clear: testCase.clear,
                    tint: testCase.tint
                ),
                testCase.expected,
                "interactive=\(testCase.interactive) clear=\(testCase.clear) tint=\(testCase.tint)"
            )
        }
    }

    // Full decision table, part 3: Reduce Transparency off, no glass.
    // All 8 interactive/clear/tint combinations. Tint beats clear; the
    // interactive flag only changes the tint strength. This is the
    // pre-existing pre-iOS 26 rendering order.
    func testGlassUnavailableDecisionTable() {
        let cases: [DecisionCase] = [
            DecisionCase(interactive: false, clear: false, tint: false, expected: .material),
            DecisionCase(interactive: false, clear: false, tint: true, expected: .materialTinted),
            DecisionCase(interactive: false, clear: true, tint: false, expected: .materialClear),
            DecisionCase(interactive: false, clear: true, tint: true, expected: .materialTinted),
            DecisionCase(interactive: true, clear: false, tint: false, expected: .material),
            DecisionCase(interactive: true, clear: false, tint: true, expected: .materialTintedInteractive),
            DecisionCase(interactive: true, clear: true, tint: false, expected: .materialClear),
            DecisionCase(interactive: true, clear: true, tint: true, expected: .materialTintedInteractive),
        ]
        for testCase in cases {
            XCTAssertEqual(
                GlassSurfaceStyle.resolve(
                    reduceTransparency: false,
                    isGlassAvailable: false,
                    interactive: testCase.interactive,
                    clear: testCase.clear,
                    tint: testCase.tint
                ),
                testCase.expected,
                "interactive=\(testCase.interactive) clear=\(testCase.clear) tint=\(testCase.tint)"
            )
        }
    }

    // The regression this type exists for: with glass available, Reduce
    // Transparency must still be able to reach the opaque surface.
    func testOpaqueSurfaceIsReachableWhenGlassIsAvailable() {
        XCTAssertEqual(
            GlassSurfaceStyle.resolve(
                reduceTransparency: true,
                isGlassAvailable: true,
                interactive: true,
                clear: true,
                tint: true
            ),
            .opaqueSurface
        )
    }
}
