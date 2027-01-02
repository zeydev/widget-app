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
        ZStack(alignment: .leading) {
            Text(committed ? (lastVerb ?? title) : (revision ? "Updated" : "Ready"))
                .hidden().accessibilityHidden(true)
            Text(title)
                .foregroundStyle(committed ? theme.text : theme.textMuted)
        }
        .font(theme.body(size: 16).weight(.medium))
        .lineLimit(textSize.isAccessibilitySize ? 2 : 1, reservesSpace: true)
        .minimumScaleFactor(0.8)
        .clipped()
        .transaction { $0.animation = nil }
        .onChange(of: title, initial: true) { _, word in
            if !committed { lastVerb = word }
        }
    }
}

/// Clear a translucent pane from the corner under the working mark.
/// Only the pane moves. The live tile is never masked or transformed.
struct SillChatArrival: View {
    let size: WidgetSize
    let drawable: Bool
    let animate: Bool
    @Environment(\.accessibilityReduceTransparency) private var opaque
    private enum Phase { case idle, waiting, clearing }
    @State private var phase = Phase.idle

    var body: some View {
        GeometryReader { proxy in
            if phase != .idle && animate && !opaque {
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
        .onChange(of: drawable, initial: true) { previous, current in
            // Arm only on a mounted placeholder. A missing later layout,
            // a return to chat or a change in visibility cannot replay it.
            if previous == current && !current { phase = .waiting }
            guard current, phase == .waiting else { return }
            guard animate && !opaque else { phase = .idle; return }
            withAnimation(Motion.spring(.screenArrival, reduceMotion: false)) {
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
