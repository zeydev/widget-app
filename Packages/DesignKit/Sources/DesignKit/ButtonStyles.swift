import SwiftUI

private struct PressEffect: ViewModifier {
    let isPressed: Bool
    let surface: PressButtonStyle.Surface
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let feedback = Motion.Press(surface, isPressed: isPressed, isEnabled: isEnabled, reduceMotion: reduceMotion)
        // Scope the transaction to the contact effect. A simultaneous label
        // change (e.g. a count or progress indicator) stays immediate.
        content.animation(feedback.animation) { label in
            label.opacity(feedback.opacity).scaleEffect(feedback.scale)
        }
    }
}

public struct PressButtonStyle: ButtonStyle {
    public enum Surface: Sendable {
        case label, filled, card, none
    }

    private let surface: Surface

    public init() { surface = .label }
    public init(surface: Surface) { self.surface = surface }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(PressEffect(isPressed: configuration.isPressed, surface: surface))
    }
}

public struct PrimaryButtonStyle: ButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        Styled(configuration: configuration)
    }

    private struct Styled: View {
        let configuration: Configuration
        @Environment(\.theme) private var theme

        var body: some View {
            configuration.label
                .font(theme.body(size: 17).weight(.semibold))
                .foregroundStyle(theme.background)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(theme.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .modifier(PressEffect(isPressed: configuration.isPressed, surface: .filled))
                .contentShape(Rectangle())
        }
    }
}

public struct SecondaryButtonStyle: ButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        Styled(configuration: configuration)
    }

    private struct Styled: View {
        let configuration: Configuration
        @Environment(\.theme) private var theme

        var body: some View {
            configuration.label
                .font(theme.body(size: 17).weight(.medium))
                .foregroundStyle(theme.text)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(theme.rule))
                .modifier(PressEffect(isPressed: configuration.isPressed, surface: .filled))
                .contentShape(Rectangle())
        }
    }
}
