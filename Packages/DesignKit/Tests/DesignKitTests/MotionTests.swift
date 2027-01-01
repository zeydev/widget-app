@testable import DesignKit
import XCTest

final class MotionTests: XCTestCase {

    private var durations: [Double] {
        [Motion.Duration.press, Motion.Duration.fast, Motion.Duration.standard, Motion.Duration.exit, 0.3]
    }

    private var springs: [Motion.Spring] {
        [.press, .pressSubtle, .screenArrival, .celebration, .sheetSnap]
    }

    // Reduce Motion on: every curve helper must return nil so callers jump
    // instantly (`withAnimation(nil)` / `.animation(nil)`).
    func testReduceMotionReturnsNilForTimingCurves() {
        for duration in durations {
            XCTAssertNil(Motion.out(duration, reduceMotion: true), "out(\(duration))")
            XCTAssertNil(Motion.inOut(duration, reduceMotion: true), "inOut(\(duration))")
            XCTAssertNil(Motion.tab(duration, reduceMotion: true), "tab(\(duration))")
        }
    }

    func testReduceMotionReturnsNilForEverySpring() {
        for spring in springs {
            XCTAssertNil(Motion.spring(spring, reduceMotion: true), "\(spring)")
        }
    }

    // Reduce Motion off: every helper must return a real animation. The
    // curves/springs are opaque values, so presence/absence is the
    // pure-logic contract that is testable.
    func testNoReduceMotionReturnsAnimationForTimingCurves() {
        for duration in durations {
            XCTAssertNotNil(Motion.out(duration, reduceMotion: false), "out(\(duration))")
            XCTAssertNotNil(Motion.inOut(duration, reduceMotion: false), "inOut(\(duration))")
            XCTAssertNotNil(Motion.tab(duration, reduceMotion: false), "tab(\(duration))")
        }
    }

    func testNoReduceMotionReturnsAnimationForEverySpring() {
        for spring in springs {
            XCTAssertNotNil(Motion.spring(spring, reduceMotion: false), "\(spring)")
        }
    }

    func testDurationTokensArePositive() {
        XCTAssertGreaterThan(Motion.Duration.press, 0)
        XCTAssertGreaterThan(Motion.Duration.fast, 0)
        XCTAssertGreaterThan(Motion.Duration.standard, 0)
        XCTAssertGreaterThan(Motion.Duration.exit, 0)
        // Durations stay in the snappy range the tokens were chosen for.
        XCTAssertLessThan(Motion.Duration.standard, 1)
    }

    func testDurationTokensKeepTheirOrder() {
        XCTAssertLessThan(Motion.Duration.press, Motion.Duration.fast)
        XCTAssertLessThan(Motion.Duration.fast, Motion.Duration.standard)
    }

    func testContactCompressesOnlySolidControlsAndCards() {
        let label = Motion.Press(.label, isPressed: true, isEnabled: true, reduceMotion: false)
        let filled = Motion.Press(.filled, isPressed: true, isEnabled: true, reduceMotion: false)
        let card = Motion.Press(.card, isPressed: true, isEnabled: true, reduceMotion: false)
        XCTAssertEqual(label.scale, 1)
        XCTAssertEqual(filled.scale, 0.97)
        XCTAssertEqual(card.scale, 0.98)
        for contact in [label, filled, card] {
            XCTAssertGreaterThan(contact.opacity, 0)
            XCTAssertLessThan(contact.opacity, 1)
            XCTAssertEqual(contact.animation, Motion.out(0.16, reduceMotion: false))
        }
    }

    func testReleaseAndCancellationReturnToRestFasterThanContact() {
        for surface in [PressButtonStyle.Surface.label, .filled, .card] {
            let released = Motion.Press(surface, isPressed: false, isEnabled: true, reduceMotion: false)
            XCTAssertEqual(released.scale, 1)
            XCTAssertEqual(released.opacity, 1)
            XCTAssertEqual(released.animation, Motion.out(0.10, reduceMotion: false))
        }
    }

    func testReducedPressGivesImmediateLightFeedbackWithoutTravel() {
        for surface in [PressButtonStyle.Surface.label, .filled, .card] {
            for pressed in [true, false] {
                let feedback = Motion.Press(surface, isPressed: pressed, isEnabled: true, reduceMotion: true)
                XCTAssertEqual(feedback.scale, 1)
                XCTAssertNil(feedback.animation)
                if pressed {
                    XCTAssertLessThan(feedback.opacity, 1)
                } else {
                    XCTAssertEqual(feedback.opacity, 1)
                }
            }
        }
    }

    func testDisabledAndInertSurfacesStayAtRestEvenDuringContact() {
        for surface in [PressButtonStyle.Surface.label, .filled, .card, .none] {
            for enabled in [true, false] where !enabled || surface == .none {
                for reduced in [true, false] {
                    for pressed in [true, false] {
                        let feedback = Motion.Press(surface, isPressed: pressed, isEnabled: enabled, reduceMotion: reduced)
                        XCTAssertEqual(feedback.scale, 1)
                        XCTAssertEqual(feedback.opacity, 1)
                        XCTAssertNil(feedback.animation)
                    }
                }
            }
        }
    }

    func testPressTokensAreSane() {
        XCTAssertGreaterThan(Motion.pressOpacity, 0)
        XCTAssertLessThan(Motion.pressOpacity, 1)
        XCTAssertGreaterThan(Motion.sinkDepth, 0)
    }
}
