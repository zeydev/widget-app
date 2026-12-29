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
        VStack(alignment: .leading, spacing: 2) {
            Image(systemName: "lock")
                .font(.body.weight(.semibold))
                .foregroundStyle(muted)
                .accessibilityHidden(true)
            Spacer(minLength: 4)
            Text(WidgetPauseText.title(name: name, limit: nameLimit))
                .font((size == .small ? Font.subheadline : .headline).weight(.semibold))
                .foregroundStyle(text)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
                .accessibilityLabel(WidgetPauseText.title(name: name))
            Text(WidgetPauseText.action)
                .font(size == .small ? .caption : .subheadline)
                .foregroundStyle(muted)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
        }
        .multilineTextAlignment(.leading)
        .dynamicTypeSize(...largestText)
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    /// Small is the narrowest, so only it shortens earlier than the app's
    /// 60-character name cap.
    private var nameLimit: Int {
        switch size {
        case .small, .rectangular, .circular: 26
        case .medium, .large: 60
        }
    }

    /// The largest text at which "is paused" still fits.
    private var largestText: DynamicTypeSize {
        switch size {
        case .small, .rectangular, .circular: .xxxLarge
        case .medium: .accessibility1
        case .large: .accessibility3
        }
    }

    static func background(_ scheme: ColorScheme) -> Color { color(scheme, SillPalette.surface) }
    private var text: Color { Self.color(colorScheme, SillPalette.text) }
    private var muted: Color { Self.color(colorScheme, SillPalette.textMuted) }

    private static func color(_ scheme: ColorScheme, _ pair: SillPalette.Pair) -> Color {
        let value = scheme == .dark ? pair.dark : pair.light
        return Color(
            red: Double((value >> 16) & 255) / 255,
            green: Double((value >> 8) & 255) / 255,
            blue: Double(value & 255) / 255
        )
    }
}
