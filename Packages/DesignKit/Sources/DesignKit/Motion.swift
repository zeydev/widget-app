import SwiftUI

/// Motion tokens: shared durations and curves so screens feel related.
/// Every helper takes `reduceMotion` (read `@Environment(\.accessibilityReduceMotion)`)
/// and returns nil when it is on, so `withAnimation(nil)` / `.animation(nil)` jumps instantly.
public enum Motion {
    public enum Duration {
        public static let press: Double = 0.08
        static let release: Double = 0.10
        public static let fast: Double = 0.16
        public static let standard: Double = 0.22
        public static let exit: Double = 0.14
    }

    public static let pressOpacity: Double = 0.82
    public static let sinkDepth: CGFloat = 2

    struct Press {
        let scale: CGFloat
        let opacity: Double
        let animation: Animation?

        init(_ surface: PressButtonStyle.Surface, isPressed: Bool, isEnabled: Bool, reduceMotion: Bool) {
            let active = isEnabled && isPressed && surface != .none
            let compressed = active && !reduceMotion
            switch surface {
            case .label, .none:
                scale = 1
                opacity = active ? Motion.pressOpacity : 1
            case .filled:
                scale = compressed ? 0.97 : 1
                opacity = active ? 0.88 : 1
            case .card:
                scale = compressed ? 0.98 : 1
                opacity = active ? 0.92 : 1
            }
            animation = isEnabled && surface != .none
                ? Motion.out(active ? Duration.fast : Duration.release, reduceMotion: reduceMotion)
                : nil
        }
    }

    public static func out(_ duration: Double, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: duration)
    }

    public static func inOut(_ duration: Double, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .timingCurve(0.77, 0, 0.175, 1, duration: duration)
    }

    public static func tab(_ duration: Double, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .timingCurve(0.22, 1, 0.36, 1, duration: duration)
    }

    public enum Spring {
        case press, pressSubtle, screenArrival, celebration, sheetSnap

        var values: (mass: Double, stiffness: Double, damping: Double) {
            switch self {
            case .press: (1, 200, 12)
            case .pressSubtle: (1, 240, 16)
            case .screenArrival: (1, 280, 32)
            case .celebration: (1, 150, 8)
            case .sheetSnap: (0.6, 220, 20)
            }
        }
    }

    public static func spring(_ spring: Spring, reduceMotion: Bool) -> Animation? {
        guard !reduceMotion else { return nil }
        let v = spring.values
        return .interpolatingSpring(mass: v.mass, stiffness: v.stiffness, damping: v.damping)
    }
}
