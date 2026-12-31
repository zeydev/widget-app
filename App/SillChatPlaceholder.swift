import DesignKit
import SwiftUI
import WidgetCore

/// Sized like the eventual widget so the transcript stays in place.
struct SillChatPlaceholder: View {
    let size: WidgetSize
    @Environment(\.theme) private var theme

    var body: some View {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
            .fill(theme.textMuted.opacity(0.05))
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
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(theme.rule.opacity(0.45), lineWidth: 1)
            }
    }
}
