import DesignKit
import SwiftUI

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

/// Only insertion of the first partial gains definition. Subsequent
/// partials and the committed result update the same tile in place.
struct SillChatArrival: ViewModifier {
    let artworkAttempt: UUID?
    let animate: Bool
    @State private var shownAttempt: UUID?
    @Environment(\.accessibilityReduceTransparency) private var opaque

    func body(content: Content) -> some View {
        content
            .opacity(animate && !opaque && artworkAttempt != nil && shownAttempt != artworkAttempt ? 0.72 : 1)
            .onChange(of: artworkAttempt, initial: true) { _, attempt in
                guard let attempt, shownAttempt != attempt else { return }
                withAnimation(Motion.out(Motion.Duration.fast, reduceMotion: !animate || opaque)) {
                    shownAttempt = attempt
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
