import BillingKit
import DesignKit
import SwiftUI

/// The texture and the color fade together. Neither sits over the content.
struct SillPearlGlow: View {
    enum Placement {
        case library, chat, offer(Color)
    }

    var placement: Placement = .library
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var opaque

    @ViewBuilder var body: some View {
        if !opaque {
            GeometryReader { bounds in
                switch placement {
                case .library:
                    // Doop uses two separate ellipses above the top edge.
                    let w = bounds.size.width
                    let dark = scheme == .dark
                    EllipticalGradient(
                        colors: [Color(hex: dark ? 0x5EDCD9 : 0x70E7E4).opacity(dark ? 0.09 : 0.135), .clear],
                        endRadiusFraction: 0.5
                    )
                    .frame(width: 336, height: 190)
                    .position(x: w * 0.8, y: -10)
                    EllipticalGradient(
                        colors: [Color(hex: dark ? 0x1F2A4F : 0xCDD7FF), .clear],
                        endRadiusFraction: 0.495
                    )
                    .frame(width: 594, height: 336)
                    .position(x: w / 2, y: -7)
                    Image("SillGrain").resizable(resizingMode: .tile)
                        .opacity(dark ? 0.065 : 0.084)
                        .frame(width: 610, height: 332)
                        .mask(falloff)
                        .position(x: w / 2, y: -7)
                case .chat:
                    // Doop's two ellipses sit just above the center of the mark.
                    let dark = scheme == .dark
                    let x = bounds.size.width / 2 - 20
                    let y = max(112, bounds.size.height * 0.34 - 35)
                    let blue = Color(hex: dark ? 0x242E4F : 0xD2DBFF)
                    let sea = Color(hex: dark ? 0x5EDCD9 : 0x70E7E4)
                    EllipticalGradient(
                        colors: [blue.opacity(0.68), blue.opacity(0)], endRadiusFraction: 0.49
                    )
                    .frame(width: 356, height: 224)
                    .position(x: x, y: y)
                    EllipticalGradient(
                        colors: [sea.opacity(dark ? 0.09 : 0.135), sea.opacity(0)], endRadiusFraction: 0.5
                    )
                    .frame(width: 218, height: 164)
                    .position(x: x + 71, y: y + 12)
                    Image("SillGrain").resizable(resizingMode: .tile)
                        .opacity(dark ? 0.065 : 0.084)
                        .frame(width: 354, height: 220)
                        .mask(falloff)
                        .position(x: x + 16, y: y + 5)
                case .offer(let color):
                    wash(color.opacity(scheme == .dark ? 0.30 : 0.20))
                        .frame(height: 208)
                        .mask(LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom))
                }
            }
            .clipped()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private var falloff: some View {
        EllipticalGradient(colors: [.black, .black.opacity(0.62), .clear], endRadiusFraction: 0.5)
    }

    private func wash(_ color: Color) -> some View {
        color.overlay {
            Image("SillGrain").resizable(resizingMode: .tile)
                .opacity(scheme == .dark ? 0.065 : 0.084)
        }
    }
}

struct SillWorkingMark: View {
    let start: Date?
    var width: CGFloat = 43
    var committedAt: Date? = nil
    var revision = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    @State private var rippleStart: Date?

    private var landingDuration: Double {
        revision ? Motion.Duration.fast : Motion.Duration.standard
    }

    var body: some View {
        ZStack {
            if let committedAt {
                if let start, rippleStart == start, !reduceMotion, scenePhase == .active,
                   -committedAt.timeIntervalSinceNow < landingDuration {
                    let duration = landingDuration
                    let count = Int(ceil(duration * 120))
                    let frames = (0...count).map { committedAt.addingTimeInterval(duration * Double($0) / Double(count)) }
                    TimelineView(.explicit(frames)) { tick in
                        panes(elapsed: committedAt.timeIntervalSince(start),
                              progress: min(1, max(0, tick.date.timeIntervalSince(committedAt) / duration)))
                    }
                } else {
                    panes(elapsed: 0, progress: 1)
                }
            } else if let start, !reduceMotion, scenePhase == .active {
                TimelineView(.animation) { tick in
                    panes(elapsed: tick.date.timeIntervalSince(start), progress: 0)
                }
            } else {
                Image("SillLogo").resizable().scaledToFit()
            }
        }
        .frame(width: width, height: width * 24 / 43)
        // Only continue a ripple we saw. Returning during a landing stays still.
        .onChange(of: start, initial: true) { _, value in
            rippleStart = committedAt == nil ? value : nil
        }
        .onDisappear { rippleStart = nil }
        .transaction { $0.animation = nil }
        .accessibilityHidden(true)
    }

    private func panes(elapsed: Double, progress t: Double) -> some View {
        // The three SVGs share a viewBox centered at (-3, 0.5). Rotate
        // each face about its own center by the shortest turn to upright.
        let gather = t * t * (3 - 2 * t)
        return ZStack {
            layer("Opal", time: elapsed - 0.310, x: 55.5531637, y: 1.8695549,
                  turn: 21.6832, target: 12, progress: t, gather: gather)
            layer("Periwinkle", time: elapsed - 0.155, x: 0.8314633, y: -3.5342817,
                  turn: 41.6832, target: 0, progress: t, gather: gather)
            layer("Cobalt", time: elapsed, x: -55.2861408, y: 3.0307681,
                  turn: -28.3168, target: -12, progress: t, gather: gather)
        }
    }

    private func layer(_ name: String, time: Double, x: Double, y: Double,
                       turn: Double, target: Double, progress t: Double, gather: Double) -> some View {
        var lift = Self.rise(time)
        if t > 0 {
            // Carry the ripple's velocity into the gather, then stop at rest.
            let velocity = (Self.rise(time + 1.0 / 120) - lift) * 120
            let tangent = lift < 0 ? min(velocity * landingDuration, -3 * lift)
                                   : max(-3 * lift, min(0, velocity * landingDuration))
            lift = (1 - t) * (1 - t) * (lift * (1 + 2 * t) + tangent * t)
        }
        let unit = width / 242
        let pivot = UnitPoint(x: 0.5 + x / 242, y: 0.5 + y / 135)
        return Image("SillLogo" + name).resizable().scaledToFit()
            .rotationEffect(.degrees(turn * gather), anchor: pivot)
            .overlay {
                if name == "Cobalt", committedAt != nil {
                    Image(systemName: "checkmark")
                        .font(.system(size: 64 * unit, weight: .heavy))
                        .foregroundStyle(.white)
                        .opacity(gather * gather)
                        .offset(x: x * unit, y: (y + (revision ? 0 : 5 * (1 - gather))) * unit)
                }
            }
            .offset(x: (target - x) * gather * unit, y: (lift - y * gather) * unit)
    }

    // Doop sillRipple in the SVG's 242-unit viewBox. Each pane dips,
    // lifts, then settles. A single clock keeps all three in phase.
    private static func rise(_ time: Double) -> Double {
        let t = max(0, time).truncatingRemainder(dividingBy: 1.46) / 1.46
        func segment(_ from: Double, _ to: Double, _ a: Double, _ b: Double,
                     _ x1: Double = 0.4, _ x2: Double = 0.25) -> Double {
            let curve = UnitCurve.bezier(startControlPoint: UnitPoint(x: x1, y: 0),
                                         endControlPoint: UnitPoint(x: x2, y: 1))
            return a + (b - a) * curve.value(at: (t - from) / (to - from))
        }
        switch t {
        case ..<0.09: return segment(0, 0.09, 0, 5)
        case ..<0.32: return segment(0.09, 0.32, 5, -34, 0.32, 0.2)
        case ..<0.58: return segment(0.32, 0.58, -34, 6, 0.47, 0.31)
        case ..<0.73: return segment(0.58, 0.73, 6, -1)
        case ..<0.78: return segment(0.73, 0.78, -1, 0)
        default: return 0
        }
    }
}

struct SillUsageCard: View {
    let status: BuildAllowanceStatus
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let percent = status.committed * 100 / max(status.limit, 1)
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 5))
            : AnyLayout(HStackLayout())
        VStack(alignment: .leading, spacing: 12) {
            layout {
                Text("Monthly usage")
                    .font(theme.body(size: 17).weight(.semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("\(percent)% used").font(theme.body(size: 15).monospacedDigit())
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)
            }
            ProgressView(value: Double(status.committed), total: Double(max(1, status.limit)))
                .tint(theme.accent)
                .accessibilityHidden(true)
            Text("Resets \(status.resetDateText)")
                .font(theme.body(size: 14))
                .foregroundStyle(theme.textMuted)
        }
        .foregroundStyle(theme.text)
        .padding(18)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 20))
        .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(theme.rule, lineWidth: 1) }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("settings-build-usage")
    }
}
