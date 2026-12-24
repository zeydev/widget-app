import SharedStore
import SwiftUI
import WidgetCore

/// What a placed widget shows after a subscription ended. Plain on purpose: a
/// blank widget looks broken, and nothing of the design may show through.
struct PausedWidgetCard: View {
    let name: String
    let size: WidgetSize

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "lock.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(muted)
                .padding(.bottom, 2)
                .accessibilityHidden(true)
            // Small fits about three short lines, the others one or two long ones.
            Text(WidgetPauseText.title(name: name, limit: size == .small ? 26 : 60))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(text)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
                .accessibilityLabel(WidgetPauseText.title(name: name))
            Text(WidgetPauseText.action)
                .font(.caption)
                .foregroundStyle(muted)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
        }
        .multilineTextAlignment(.center)
        // Above this, "is paused" no longer fits a small widget.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // Copied from App/SillTheme.swift (surface, text, textMuted), which this
    // extension target cannot import. Keep the two copies in sync.
    static func background(_ scheme: ColorScheme) -> Color { color(scheme, 0xFFFFFF, 0x17171A) }
    private var text: Color { Self.color(colorScheme, 0x0A0A0B, 0xFAFAFA) }
    private var muted: Color { Self.color(colorScheme, 0x50535A, 0xB0B2BA) }

    private static func color(_ scheme: ColorScheme, _ light: UInt32, _ dark: UInt32) -> Color {
        let value = scheme == .dark ? dark : light
        return Color(
            red: Double((value >> 16) & 255) / 255,
            green: Double((value >> 8) & 255) / 255,
            blue: Double(value & 255) / 255
        )
    }
}
