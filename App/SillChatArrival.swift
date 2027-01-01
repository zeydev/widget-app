import DesignKit
import SwiftUI

/// Only the move from work to a committed result exchanges words. Reserve
/// the wider of the two so the disclosure chevron stays at the same edge.
struct SillBuildWord: View {
    let title: String
    let committed: Bool
    let revision: Bool
    let animate: Bool
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var lastVerb: String?

    var body: some View {
        ZStack(alignment: .leading) {
            Text(committed ? (lastVerb ?? title) : (revision ? "Updated" : "Ready"))
                .hidden().accessibilityHidden(true)
            Text(title)
                .foregroundStyle(committed ? theme.text : theme.textMuted)
                .id(committed)
                .transition(.push(from: .bottom))
        }
        .font(theme.body(size: 16).weight(.medium))
        .lineLimit(textSize.isAccessibilitySize ? 2 : 1, reservesSpace: true)
        .minimumScaleFactor(0.8)
        .clipped()
        .animation(Motion.out(Motion.Duration.fast, reduceMotion: !animate || !committed ||
                              lastVerb == nil || textSize.isAccessibilitySize), value: committed)
        .onChange(of: title, initial: true) { _, word in
            if !committed { lastVerb = word }
        }
    }
}

/// Only insertion of the first drawable design gains definition. Subsequent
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

/// Keep the full label and hit target present while the blue reaches full strength.
struct SillSaveFill: View {
    let committedAt: Date?
    @State private var settled = false

    var body: some View {
        // A reconstructed header must not replay an old completion.
        let fresh = committedAt.map { -$0.timeIntervalSinceNow < Motion.Duration.fast } ?? false
        Capsule()
            .fill(SillTheme().actionFill)
            .saturation(fresh && !settled ? 0.6 : 1)
            .onAppear {
                guard !settled else { return }
                withAnimation(Motion.out(Motion.Duration.fast, reduceMotion: !fresh)) {
                    settled = true
                }
            }
    }
}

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
