import DesignKit
import SwiftUI
import UIKit
import WidgetCore

struct SillTheme: Theme {
    var background: Color { adaptive(0xF2F3F5, 0x0D0D0E) }
    var surface: Color { adaptive(0xFFFFFF, 0x1C1C1E) }
    var text: Color { adaptive(0x0A0A0B, 0xFAFAFA) }
    var textMuted: Color { adaptive(0x50535A, 0xB0B2BA) }
    var rule: Color { adaptive(0xE4E5E8, 0x38383C) }
    var accent: Color { adaptive(0x2447F9, 0xA9B7FF) }
    var positive: Color { adaptive(0x14804A, 0x54CF8D) }
    var warning: Color { adaptive(0x855F38, 0xF4BE86) }
    var danger: Color { adaptive(0xAE2826, 0xFF8C87) }
    var actionFill: Color { Color(hex: 0x2447F9) }

    func display(size: CGFloat) -> Font { scaled(size, .title2, weight: .bold) }
    func body(size: CGFloat) -> Font { scaled(size, .body) }

    private func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let value = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((value >> 16) & 255) / 255,
                green: CGFloat((value >> 8) & 255) / 255,
                blue: CGFloat(value & 255) / 255, alpha: 1
            )
        })
    }
}

struct SillPrimaryButton: View {
    let title: String
    let action: () -> Void

    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(theme.body(size: 17).weight(.semibold))
                .multilineTextAlignment(.center)
                .padding(.vertical, 15)
                .padding(.horizontal, 18)
                .frame(maxWidth: .infinity, minHeight: 52)
                .foregroundStyle(.white)
                .background(
                    SillTheme().actionFill.opacity(isEnabled ? 1 : 0.5),
                    in: Capsule()
                )
                .contentShape(Capsule())
        }
        .buttonStyle(SillPressStyle())
    }
}

struct SillRoundButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        if #available(iOS 26, *) {
            Button(action: action) {
                Image(systemName: symbol)
                    .font(theme.body(size: 16).weight(.semibold))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.glass)
            .accessibilityLabel(Text(label))
        } else {
            Button(action: action) {
                Image(systemName: symbol)
                    .font(theme.body(size: 16).weight(.semibold))
                    .frame(width: 40, height: 40)
                    .foregroundStyle(theme.text)
                    .sillGlass(in: Circle(), interactive: true)
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(SillPressStyle())
            .accessibilityLabel(Text(label))
        }
    }
}

private struct SillPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? Motion.pressOpacity : 1)
            .animation(Motion.out(Motion.Duration.press, reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

/// Liquid Glass surface with a material fallback below iOS 26. Interactive
/// glass is only for elements that respond to touch, per Apple guidance.
private struct SillGlassModifier<S: Shape>: ViewModifier {
    let shape: S
    let interactive: Bool
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            if interactive {
                content.glassEffect(.regular.interactive(), in: shape)
            } else {
                content.glassEffect(.regular, in: shape)
            }
        } else {
            content
                .background(reduceTransparency ? AnyShapeStyle(.regularMaterial) : AnyShapeStyle(.ultraThinMaterial), in: shape)
                .overlay {
                    shape.stroke(theme.rule.opacity(0.45), lineWidth: 0.5)
                }
                .shadow(color: .black.opacity(0.08), radius: 8, y: 2)
        }
    }
}

extension View {
    func sillGlass<S: Shape>(in shape: S, interactive: Bool = false) -> some View {
        modifier(SillGlassModifier(shape: shape, interactive: interactive))
    }
}

struct SillWidgetTile: View {
    let design: WidgetDesign
    let size: WidgetSize
    var appearance: ColorScheme? = nil

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        WidgetView(design: design, size: size, now: .now, timeZone: .current, colorScheme: appearance ?? colorScheme)
            .aspectRatio(size.referenceWidth / size.referenceHeight, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .accessibilityElement(children: .combine)
    }
}
