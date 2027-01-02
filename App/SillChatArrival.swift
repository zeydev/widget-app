import DesignKit
import SwiftUI
import WidgetCore

/// Reserve the wider of the last verb and the result so the disclosure
/// chevron stays put when the title changes alongside Preview.
struct SillBuildWord: View {
    let title: String
    let committed: Bool
    let revision: Bool
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var lastVerb: String?

    var body: some View {
        Group {
            if textSize.isAccessibilitySize {
                // Measure the longest phase at the available width. A short
                // title stays centered with the mark even when this wraps.
                ZStack(alignment: .leading) {
                    Text("Looking up data")
                        .hidden().accessibilityHidden(true)
                    word
                }
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
            } else {
                ZStack(alignment: .leading) {
                    Text(committed ? (lastVerb ?? title) : (revision ? "Updated" : "Ready"))
                        .hidden().accessibilityHidden(true)
                    word
                }
                .lineLimit(1, reservesSpace: true)
                .minimumScaleFactor(0.8)
                .clipped()
            }
        }
        .font(theme.body(size: 16).weight(.medium))
        .transaction { $0.animation = nil }
        .onChange(of: title, initial: true) { _, word in
            if !committed { lastVerb = word }
        }
    }

    private var word: some View {
        Text(title)
            .foregroundStyle(committed ? theme.text : theme.textMuted)
    }
}

/// Clear the corner pane on first use. On revisions, just let the
/// placeholder recede over the first draft. The live tile stays still.
struct SillChatArrival: View {
    let size: WidgetSize
    let drawable: Bool
    let animate: Bool
    let revision: Bool
    @Environment(\.accessibilityReduceTransparency) private var opaque
    private enum Phase { case idle, waiting, clearing }
    @State private var phase = Phase.idle

    var body: some View {
        GeometryReader { proxy in
            if revision {
                if phase != .idle && animate && !opaque {
                    SillChatPlaceholder(size: size)
                        .opacity(phase == .waiting ? 1 : 0)
                        .opacity(drawable ? 1 : 0)
                        .transition(.identity)
                }
            } else if phase != .idle && animate && !opaque {
                let bounds = proxy.size
                let radius = 22 * bounds.width / CGFloat(size.referenceWidth)
                RadialGradient(stops: [
                    .init(color: .clear, location: 0.25),
                    .init(color: SillTheme().pearlLabel.opacity(0.125), location: 0.29),
                    .init(color: SillTheme().pearlSelection.opacity(0.60), location: 0.42)
                ], center: .topLeading, startRadius: 0, endRadius: hypot(bounds.width, bounds.height))
                .scaleEffect(phase == .clearing ? 4.5 : 1, anchor: .topLeading)
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                .opacity(drawable ? 1 : 0)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: animate && !opaque) { _, allowed in
            if revision && !allowed && phase == .clearing { phase = .idle }
        }
        .onChange(of: drawable, initial: true) { previous, current in
            // Arm only on a mounted placeholder. A missing later layout,
            // a return to chat or a change in visibility cannot replay it.
            if previous == current && !current { phase = .waiting }
            if revision && previous && !current { phase = .idle }
            guard current, phase == .waiting else { return }
            guard animate && !opaque else { phase = .idle; return }
            let animation = revision
                ? Motion.out(Motion.Duration.fast, reduceMotion: false)
                : Motion.spring(.screenArrival, reduceMotion: false)
            withAnimation(animation) {
                phase = .clearing
            } completion: {
                phase = .idle
            }
        }
    }
}

/// Keep the full 44-point touch target around the inset surface.
struct SillPreviewBacking: View {
    @Environment(\.accessibilityReduceTransparency) private var opaque

    var body: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(opaque ? SillTheme().pearlSelection : SillTheme().pearlLabel.opacity(0.09))
            .padding(.vertical, 6)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// A watched first commit gathers two corners with the checked fan.
/// Mounting with an existing commit starts at rest, including after scroll.
struct SillReadyPanes: View {
    let size: WidgetSize
    let committedAt: Date?
    @Environment(\.accessibilityReduceTransparency) private var opaque

    var body: some View {
        GeometryReader { _ in
            if !opaque {
                KeyframeAnimator(initialValue: 1.0, trigger: committedAt) { t in
                    ZStack {
                        if committedAt != nil && t < 1 {
                            corners(spread: CGFloat(1 - t * t * (3 - 2 * t)))
                        }
                    }
                } keyframes: { _ in
                    MoveKeyframe(0.0)
                    LinearKeyframe(1.0, duration: Motion.Duration.standard)
                }
            }
        }
        .transaction { $0.animation = nil }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func corners(spread: CGFloat) -> some View {
        Canvas { context, bounds in
            let canvas = CGRect(origin: .zero, size: bounds)
            let tile = canvas.insetBy(dx: 12, dy: 12)
            guard tile.width > 0, tile.height > 0 else { return }
            let radius = 22 * tile.width / CGFloat(size.referenceWidth)
            // Protect transparent pixels too. Never composite onto the artwork.
            var outside = Path(canvas)
            outside.addPath(RoundedRectangle(cornerRadius: radius + 1, style: .continuous)
                .path(in: tile.insetBy(dx: -1, dy: -1)))
            context.clip(to: outside, style: FillStyle(eoFill: true))

            // Each sheet tapers back inside the tile well before the next corner.
            let face = CGRect(x: 0, y: 0, width: tile.width * 0.8, height: tile.height * 0.8)
            let path = RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: face)
            for cobalt in [true, false] {
                var pane = context
                pane.translateBy(x: cobalt ? tile.minX : tile.maxX, y: cobalt ? tile.minY : tile.maxY)
                if !cobalt { pane.scaleBy(x: -1, y: -1) }
                let reach: CGFloat = (cobalt ? 11 : 9) * spread
                let lift: CGFloat = (cobalt ? 6 : 7) * spread
                pane.concatenate(CGAffineTransform(a: 1, b: lift / (tile.width * 0.60),
                                                   c: reach / (tile.height * 0.68), d: 1,
                                                   tx: -reach, ty: -lift))
                let colors = cobalt ? [Color(hex: 0x4789FF), SillTheme().actionFill]
                                    : [Color(hex: 0x70E7E4), Color(hex: 0x88B1FF)]
                pane.fill(path, with: .linearGradient(Gradient(colors: colors), startPoint: .zero,
                    endPoint: CGPoint(x: face.midX, y: face.midY)))
            }
        }
        .padding(-12)
    }
}
