import DesignKit
import SwiftUI
import WidgetCore

/// Sized like the eventual widget so the transcript stays in place.
struct SillChatPlaceholder: View {
    let size: WidgetSize
    let start: Date
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
            .fill(Color(hex: scheme == .dark ? 0x1C1C20 : 0xF8F9FB))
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
                .foregroundStyle(Color(hex: scheme == .dark ? 0x323238 : 0xE7E9F0))
            }
            .overlay {
                if !reduceMotion && !opaque {
                    TimelineView(.animation) { frame in
                        let elapsed = max(0, frame.date.timeIntervalSince(start))
                        let phase = elapsed.truncatingRemainder(dividingBy: 1.58) / 1.58
                        let slide = UnitCurve.easeInOut.value(at: phase) * 2 - 1
                        GeometryReader { proxy in
                            // 115 degrees in CSS, bright between the 18% and 82% stops.
                            let width = max(1, proxy.size.width)
                            let height = max(1, proxy.size.height)
                            let reach = (0.9063 * width + 0.4226 * height) * 0.32
                            let dx = reach * 0.9063 / width
                            let dy = reach * 0.4226 / height
                            LinearGradient(
                                colors: [.clear, .white.opacity(scheme == .dark ? 0.065 : 0.72), .clear],
                                startPoint: UnitPoint(x: 0.5 - dx, y: 0.5 - dy),
                                endPoint: UnitPoint(x: 0.5 + dx, y: 0.5 + dy)
                            )
                            .offset(x: slide * width)
                        }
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
