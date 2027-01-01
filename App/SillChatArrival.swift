import DesignKit
import SwiftUI

/// Only a first result with no drawable partial seats into the reserved space.
struct SillChatArrival: ViewModifier {
    let direct: Bool
    @State private var seated = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(direct && !seated && !reduceMotion ? 0.97 : 1, anchor: .topLeading)
            .onAppear {
                withAnimation(Motion.out(Motion.Duration.standard, reduceMotion: reduceMotion || !direct)) {
                    seated = true
                }
            }
    }
}
