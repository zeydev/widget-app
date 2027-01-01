import DesignKit
import SwiftUI

/// A partial stays planted. Only the new action and a direct first tile settle.
struct SillChatArrival: ViewModifier {
    let direct: Bool
    var preview = false
    @State private var seated = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let arriving = direct && !seated && !reduceMotion
        content
            .scaleEffect(arriving ? (preview ? 0.94 : 0.97) : 1, anchor: preview ? .trailing : .topLeading)
            .opacity(arriving && preview ? 0.6 : 1)
            .onAppear {
                withAnimation(Motion.out(preview ? Motion.Duration.fast : Motion.Duration.standard,
                                         reduceMotion: reduceMotion || !direct)) {
                    seated = true
                }
            }
    }
}
