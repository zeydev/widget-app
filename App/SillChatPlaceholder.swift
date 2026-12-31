import DesignKit
import SwiftUI
import WidgetCore

/// Sized like the eventual widget so the transcript stays in place.
struct SillChatPlaceholder: View {
    let size: WidgetSize
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
            .fill(theme.textMuted.opacity(scheme == .dark ? 0.10 : 0.06))
            .aspectRatio(CGFloat(size.referenceWidth) / CGFloat(size.referenceHeight), contentMode: .fit)
            .overlay {
                GeometryReader { proxy in
                    let width = proxy.size.width
                    VStack(alignment: .leading, spacing: 14) {
                        Capsule().frame(width: width * 0.17, height: 11)
                        RoundedRectangle(cornerRadius: 12)
                            .frame(width: width * 0.24, height: min(43, proxy.size.height * 0.26))
                        Capsule().frame(width: width * 0.25, height: 11)
                    }
                    .padding(20)
                    Circle()
                        .frame(width: min(84, width * 0.24))
                        .padding(20)
                        .frame(maxWidth: .infinity, alignment: .topTrailing)
                }
                .foregroundStyle(theme.textMuted.opacity(0.11))
            }
            .overlay {
                if !reduceMotion && !opaque {
                    TimelineView(.animation(minimumInterval: 1.0 / 30)) { frame in
                        let phase = frame.date.timeIntervalSinceReferenceDate
                            .truncatingRemainder(dividingBy: 1.8) / 1.8
                        let center = phase * 2 - 0.5
                        LinearGradient(
                            colors: [.clear, .white.opacity(scheme == .dark ? 0.09 : 0.65), .clear],
                            startPoint: UnitPoint(x: center - 0.33, y: 0.44),
                            endPoint: UnitPoint(x: center + 0.33, y: 0.56)
                        )
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(theme.rule.opacity(0.45), lineWidth: 1)
            }
    }
}
