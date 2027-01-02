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
    var wide = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    @State private var rippleStart: Date?

    private var landingDuration: Double {
        revision ? Motion.Duration.fast : Motion.Duration.standard
    }

    var body: some View {
        ZStack {
            if let start, !reduceMotion, scenePhase == .active,
               committedAt == nil || rippleStart == start {
                // Freeze the ripple at commit. Start the short gather on display
                // so work between commit and rendering cannot spend its duration.
                KeyframeAnimator(initialValue: 0.0, trigger: committedAt) { progress in
                    if let committedAt {
                        panes(elapsed: committedAt.timeIntervalSince(start), progress: progress)
                    } else {
                        TimelineView(.animation) { tick in
                            panes(elapsed: tick.date.timeIntervalSince(start), progress: 0)
                        }
                    }
                } keyframes: { _ in
                    // The pane transforms supply the easing.
                    LinearKeyframe(1.0, duration: landingDuration)
                }
                .id(start)
            } else if committedAt != nil {
                panes(elapsed: 0, progress: 1)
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
        // Centers are relative to the SVG viewBox center (-3, 0.5).
        // Take the shortest turn upright and leave 12 units of each edge showing.
        let gather = t * t * (3 - 2 * t)
        return ZStack {
            layer("Opal", time: elapsed - 0.310, x: 55.55, y: 1.87,
                  turn: 21.68, target: 12, progress: t, gather: gather)
            layer("Periwinkle", time: elapsed - 0.155, x: 0.83, y: -3.53,
                  turn: 41.68, target: 0, progress: t, gather: gather)
            layer("Cobalt", time: elapsed, x: -55.29, y: 3.03,
                  turn: -28.32, target: -12, progress: t, gather: gather)
        }
    }

    private func layer(_ name: String, time: Double, x: Double, y: Double,
                       turn: Double, target: Double, progress t: Double, gather: Double) -> some View {
        var lift = t == 1 ? 0 : Self.rise(time)
        if t > 0 && t < 1 {
            // Carry the ripple's velocity into the gather, then stop at rest.
            let step = 1.0 / 120
            let velocity = (Self.rise(time + step) - lift) / step
            let tangent = lift < 0 ? min(velocity * landingDuration, -3 * lift)
                                   : max(-3 * lift, min(0, velocity * landingDuration))
            lift = (1 - t) * (1 - t) * (lift * (1 + 2 * t) + tangent * t)
        }
        let unit = width / 242
        let pivot = UnitPoint(x: 0.5 + x / 242, y: 0.5 + y / 135)
        return Image("SillLogo" + name).resizable().scaledToFit()
            .rotationEffect(.degrees(turn * gather), anchor: pivot)
            // As the panes align, open a Medium face to 175 units. With
            // the two 12-unit edges the stack is twice as wide as tall.
            .scaleEffect(x: wide ? 1 + 0.75 * gather * gather * gather : 1, y: 1, anchor: pivot)
            .overlay {
                if name == "Cobalt", committedAt != nil {
                    // Keep the check upright on the moving pane from the first
                    // frame that offers Preview.
                    Image(systemName: "checkmark")
                        .font(.system(size: 64 * unit, weight: .heavy))
                        .foregroundStyle(.white)
                        .offset(x: x * unit, y: y * unit)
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
