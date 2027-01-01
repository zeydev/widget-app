import DesignKit
import SwiftUI
import WidgetCore

/// Only the tile and its outer edge move. The button, its accessibility
/// frame and the space in the transcript have their final size throughout.
struct SillChatArrival: ViewModifier {
    let size: WidgetSize
    let revision: Bool
    let direct: Bool
    let open: Bool
    var close: (() -> Void)? = nil
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(open && direct && !revision && !reduceMotion ? 0.97 : 1, anchor: .topLeading)
            .overlay {
                if !opaque && !reduceMotion {
                    GeometryReader { proxy in
                        let radius = 22 * proxy.size.width / CGFloat(size.referenceWidth)
                        let gap: CGFloat = open ? (revision ? 2 : 4) : 0
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .inset(by: -gap - 0.75)
                            .stroke(
                                LinearGradient(
                                    colors: [SillTheme().pearlLabel, .white, .clear],
                                    startPoint: .topLeading,
                                    endPoint: UnitPoint(x: revision ? 0.15 : 0.32, y: 0.34)
                                ),
                                lineWidth: 1.5
                            )
                            .opacity(open ? (revision ? 0.65 : 1) : 0)
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
            .onAppear {
                guard open, let close else { return }
                let duration = revision ? Motion.Duration.fast : Motion.Duration.standard
                withAnimation(Motion.out(duration, reduceMotion: reduceMotion)) { close() }
            }
    }
}
