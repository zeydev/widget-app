import DesignKit
import SwiftUI
import UIKit
import WidgetCore

struct SillTheme: Theme {
    var background: Color { adaptive(0xF2F3F5, 0x000000) }
    var surface: Color { adaptive(0xFFFFFF, 0x17171A) }
    var text: Color { adaptive(0x0A0A0B, 0xFAFAFA) }
    var textMuted: Color { adaptive(0x50535A, 0xB0B2BA) }
    var rule: Color { adaptive(0xE4E5E8, 0x38383C) }
    var accent: Color { adaptive(0x2447F9, 0x5C78FF) }
    var positive: Color { adaptive(0x14804A, 0x54CF8D) }
    var warning: Color { adaptive(0x855F38, 0xF4BE86) }
    var danger: Color { adaptive(0xAE2826, 0xFF8C87) }
    /// Brand constant for filled actions. Deliberately not theme-switchable:
    /// every filled button stays Sill blue in both appearances.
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
                .foregroundStyle(isEnabled ? Color.white : theme.textMuted)
                .background(
                    isEnabled ? SillTheme().actionFill : theme.text.opacity(0.12),
                    in: Capsule()
                )
                .contentShape(Capsule())
        }
        .buttonStyle(PressButtonStyle())
    }
}

/// Circular 44pt button. The glyph uses a fixed size font on purpose: the
/// frame is fixed, so a Dynamic Type scaled font would overflow it at
/// accessibility sizes. The label carries the meaning for VoiceOver.
struct SillRoundButton: View {
    let symbol: String
    let label: String
    var plain: Bool = false
    /// Tinted Liquid Glass (brand accent behind the glyph). Used for the
    /// composer attach button so the primary composer action reads blue.
    var tinted: Bool = false
    let action: () -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        if plain {
            Button(action: action) {
                Image(systemName: symbol)
                    .font(.system(size: 19, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .foregroundStyle(theme.text)
                    .background(theme.text.opacity(0.12), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(PressButtonStyle())
            .accessibilityLabel(Text(label))
        } else {
            // One path on every OS: the glass button style sizes to its
            // label and renders an oval, while the glass effect in a fixed
            // circle shape stays a true 44pt circle. The effect itself is
            // native Liquid Glass on iOS 26 and a material below it.
            Button(action: action) {
                Image(systemName: symbol)
                    .font(.system(size: 19, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .foregroundStyle(tinted ? Color.white : theme.text)
                    .sillGlass(in: Circle(), interactive: true, tint: tinted)
                    .contentShape(Circle())
            }
            .buttonStyle(PressButtonStyle())
            .accessibilityLabel(Text(label))
        }
    }
}

/// Liquid Glass surface with a material fallback below iOS 26. Interactive
/// glass is only for elements that respond to touch, per Apple guidance.
/// Reduce Transparency resolves to the opaque surface on every OS: the
/// decision lives in `GlassSurfaceStyle` (DesignKit), this modifier only
/// renders it.
private struct SillGlassModifier<S: Shape>: ViewModifier {
    let shape: S
    let interactive: Bool
    /// Clear glass shows more of what is behind it. The dock sits over
    /// saturated wallpaper and reads too pale with regular glass.
    var clear: Bool = false
    /// Brand-tinted glass. Pairs with interactive for touch targets; below
    /// iOS 26 the tint is an accent wash over ultra-thin material.
    var tint: Bool = false
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    // VERIFY: `#available(iOS 26, *)` as a plain Bool input to the pure
    // decision; the `glassEffect` calls below stay inside an
    // `#available(iOS 26, *)` guard so the compiler still checks them.
    private var isGlassAvailable: Bool {
        if #available(iOS 26, *) {
            return true
        }
        return false
    }

    private var resolvedStyle: GlassSurfaceStyle {
        GlassSurfaceStyle.resolve(
            reduceTransparency: reduceTransparency,
            isGlassAvailable: isGlassAvailable,
            interactive: interactive,
            clear: clear,
            tint: tint
        )
    }

    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            if resolvedStyle == .opaqueSurface {
                content
                    .background(theme.surface, in: shape)
                    .overlay {
                        shape.stroke(theme.rule, lineWidth: 0.5)
                    }
            } else if resolvedStyle == .glassInteractiveTinted {
                content.glassEffect(.regular.tint(theme.accent.opacity(0.9)).interactive(), in: shape)
            } else if resolvedStyle == .glassInteractive {
                content.glassEffect(.regular.interactive(), in: shape)
            } else if resolvedStyle == .glassClear {
                content.glassEffect(.clear, in: shape)
            } else if resolvedStyle == .glassTinted {
                content.glassEffect(.regular.tint(theme.accent.opacity(0.35)), in: shape)
            } else {
                // `.glass`, plus the material styles `resolve` never returns
                // when glass is available.
                content.glassEffect(.regular, in: shape)
            }
        } else if resolvedStyle == .opaqueSurface {
            content
                .background(theme.surface, in: shape)
                .overlay {
                    shape.stroke(theme.rule, lineWidth: 0.5)
                }
        } else if resolvedStyle == .materialTintedInteractive {
            content
                .background(.ultraThinMaterial, in: shape)
                .background(theme.accent.opacity(0.55), in: shape)
                .overlay {
                    shape.stroke(theme.rule.opacity(0.45), lineWidth: 0.5)
                }
                .shadow(color: .black.opacity(0.08), radius: 8, y: 2)
        } else if resolvedStyle == .materialTinted {
            content
                .background(.ultraThinMaterial, in: shape)
                .background(theme.accent.opacity(0.25), in: shape)
                .overlay {
                    shape.stroke(theme.rule.opacity(0.45), lineWidth: 0.5)
                }
                .shadow(color: .black.opacity(0.08), radius: 8, y: 2)
        } else if resolvedStyle == .materialClear {
            content
                .background(.ultraThinMaterial, in: shape)
                .background(Color(hex: 0x2E6FF2).opacity(0.16), in: shape)
                .overlay {
                    shape.stroke(theme.rule.opacity(0.45), lineWidth: 0.5)
                }
                .shadow(color: .black.opacity(0.08), radius: 8, y: 2)
        } else {
            // `.material`, plus the glass styles `resolve` never returns
            // when glass is unavailable.
            content
                .background(.ultraThinMaterial, in: shape)
                .overlay {
                    shape.stroke(theme.rule.opacity(0.45), lineWidth: 0.5)
                }
                .shadow(color: .black.opacity(0.08), radius: 8, y: 2)
        }
    }
}

extension View {
    func sillGlass<S: Shape>(in shape: S, interactive: Bool = false, clear: Bool = false, tint: Bool = false) -> some View {
        modifier(SillGlassModifier(shape: shape, interactive: interactive, clear: clear, tint: tint))
    }
}

struct SillWidgetTile: View {
    let design: WidgetDesign
    let size: WidgetSize
    var appearance: ColorScheme? = nil
    /// Library tiles sit on the grouped background, where a white widget in
    /// light mode (or any widget in dark mode) can blend into it. The
    /// hairline does the separation in dark mode, where shadow vanishes;
    /// the soft shadow lifts the card in light mode. Preview and chat
    /// tiles keep the plain edge.
    var showsChrome: Bool = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.theme) private var theme

    var body: some View {
        GeometryReader { proxy in
            let radius = 22 * proxy.size.width / CGFloat(size.referenceWidth)
            WidgetView(design: design, size: size, now: .now, timeZone: .current, colorScheme: appearance ?? colorScheme)
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                .overlay {
                    if showsChrome {
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .stroke(theme.rule, lineWidth: 0.5)
                    }
                }
                .shadow(
                    color: .black.opacity(showsChrome ? 0.10 : 0),
                    radius: showsChrome ? 12 : 0,
                    x: 0, y: showsChrome ? 5 : 0
                )
        }
        .aspectRatio(CGFloat(size.referenceWidth) / CGFloat(size.referenceHeight), contentMode: .fit)
        .accessibilityElement(children: .combine)
    }
}
