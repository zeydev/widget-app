import DesignKit
import SwiftUI
import WidgetCore

/// Sized like the eventual widget so the transcript stays in place.
struct SillChatPlaceholder: View {
    let size: WidgetSize
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { proxy in
            let shape = RoundedRectangle(
                cornerRadius: 22 * proxy.size.width / CGFloat(size.referenceWidth), style: .continuous
            )
            shape.fill(Color(hex: scheme == .dark ? 0x1C1C20 : 0xF8F9FB))
                .overlay { shape.strokeBorder(theme.rule, lineWidth: 1) }
        }
        .aspectRatio(CGFloat(size.referenceWidth) / CGFloat(size.referenceHeight), contentMode: .fit)
    }
}
