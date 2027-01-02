import DesignKit
import SharedStore
import SwiftUI
import UIKit
import WidgetCore

struct SillTheme: Theme {
    var background: Color { adaptive(0xFFFFFF, 0x0B0B0E) }
    var surface: Color { adaptive(SillPalette.surface.light, 0x1C1C20) }
    var text: Color { adaptive(SillPalette.text.light, SillPalette.text.dark) }
    var textMuted: Color { adaptive(SillPalette.textMuted.light, SillPalette.textMuted.dark) }
    var rule: Color { adaptive(0xE6E7EC, 0x323238) }
    var accent: Color { adaptive(0x2447F9, 0x5C78FF) }
    var positive: Color { adaptive(0x14804A, 0x54CF8D) }
    var warning: Color { adaptive(0x855F38, 0xF4BE86) }
    var danger: Color { adaptive(0xAE2826, 0xFF8C87) }
    var pearlWash: Color { adaptive(0xDCE4FF, 0x1A2340) }
    var pearlLabel: Color { adaptive(0x2447F9, 0x99ADFF) }
    var pearlSelection: Color { adaptive(0xEDF1FF, 0x182445) }
    var grouped: Color { adaptive(0xF2F3F5, 0x0B0B0E) }
    /// Behind the phone in the Home Screen preview.
    var previewGround: Color { adaptive(0xF2F3F8, 0x0B0B0E) }
    /// Brand constant for filled actions. Deliberately not theme-switchable:
    /// every filled button stays Sill blue in both appearances.
    var actionFill: Color { Color(hex: 0x2447F9) }
    /// Doop fill token for chat bubbles, chips, and placeholder fills: flat
    /// grey at 12 percent in light mode, 24 percent in dark mode. App-only
    /// like `actionFill`; the DesignKit `Theme` protocol is unchanged.
    var chatFill: Color {
        Color(uiColor: UIColor { traits in
            let alpha: CGFloat = traits.userInterfaceStyle == .dark ? 0.24 : 0.12
            return UIColor(red: 118 / 255, green: 118 / 255, blue: 128 / 255, alpha: alpha)
        })
    }
    /// Doop label 3 token for chat placeholder text only.
    var chatPlaceholder: Color { adaptive(0x6C7079, 0x8B8F98) }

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
        .buttonStyle(PressButtonStyle(surface: .filled))
    }
}

/// The Library and chat have floating, fixed-size actions. Let the native
/// material own contact without applying a second scale animation.
struct SillFloatingAction<Label: View>: View {
    let action: (() -> Void)?
    @ViewBuilder let label: () -> Label

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        if let action {
            Button(action: action) {
                surface
                    .frame(minHeight: 44)
                    .contentShape(Capsule())
            }
            .buttonStyle(PressButtonStyle(surface: usesInteractiveGlass ? .none : .filled))
        } else {
            surface
                .frame(minHeight: 44)
                .accessibilityHidden(true)
        }
    }

    private var usesInteractiveGlass: Bool {
        if #available(iOS 26, *) { return action != nil && !reduceTransparency && !reduceMotion && isEnabled }
        return false
    }

    @ViewBuilder private var surface: some View {
        let blue = SillTheme().actionFill
        if #available(iOS 26, *), !reduceTransparency {
            label().glassEffect(.regular.tint(blue).interactive(usesInteractiveGlass), in: Capsule())
        } else {
            label().background(blue, in: Capsule())
        }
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
/// With Reduce Transparency on, every OS renders the solid surface
/// fallback instead of glass.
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        // Decision extracted to GlassSurfaceStyle (DesignKit) so the full
        // table is unit-tested; rendering matches the previous branches
        // case for case.
        if #available(iOS 26, *) {
            switch GlassSurfaceStyle.resolve(
                reduceTransparency: reduceTransparency,
                isGlassAvailable: true,
                interactive: interactive,
                clear: clear,
                tint: tint
            ) {
            case .opaqueSurface:
                content
                    .background(theme.surface, in: shape)
                    .overlay {
                        shape.stroke(theme.rule, lineWidth: 0.5)
                    }
            case .opaqueTintedSurfaceInteractive:
                content
                    .background(theme.accent.opacity(0.9), in: shape)
                    .background(theme.surface, in: shape)
                    .overlay {
                        shape.stroke(theme.rule, lineWidth: 0.5)
                    }
            case .opaqueTintedSurface:
                content
                    .background(theme.accent.opacity(0.35), in: shape)
                    .background(theme.surface, in: shape)
                    .overlay {
                        shape.stroke(theme.rule, lineWidth: 0.5)
                    }
            case .glassInteractiveTinted:
                content.glassEffect(.regular.tint(theme.accent.opacity(0.9)).interactive(isEnabled && !reduceMotion), in: shape)
            case .glassInteractive:
                content.glassEffect(.regular.interactive(isEnabled && !reduceMotion), in: shape)
            case .glassClear:
                content.glassEffect(.clear, in: shape)
            case .glassTinted:
                content.glassEffect(.regular.tint(theme.accent.opacity(0.35)), in: shape)
            case .glass, .material, .materialTinted, .materialTintedInteractive, .materialClear:
                // Material styles are unreachable when glass is available.
                content.glassEffect(.regular, in: shape)
            }
        } else {
            switch GlassSurfaceStyle.resolve(
                reduceTransparency: reduceTransparency,
                isGlassAvailable: false,
                interactive: interactive,
                clear: clear,
                tint: tint
            ) {
            case .opaqueSurface, .opaqueTintedSurface, .opaqueTintedSurfaceInteractive:
                content
                    .background(theme.surface, in: shape)
                    .overlay {
                        shape.stroke(theme.rule, lineWidth: 0.5)
                    }
            case .materialTintedInteractive:
                content
                    .background(.ultraThinMaterial, in: shape)
                    .background(theme.accent.opacity(0.55), in: shape)
                    .overlay {
                        shape.stroke(theme.rule.opacity(0.45), lineWidth: 0.5)
                    }
                    .shadow(color: .black.opacity(0.08), radius: 8, y: 2)
            case .materialTinted:
                content
                    .background(.ultraThinMaterial, in: shape)
                    .background(theme.accent.opacity(0.25), in: shape)
                    .overlay {
                        shape.stroke(theme.rule.opacity(0.45), lineWidth: 0.5)
                    }
                    .shadow(color: .black.opacity(0.08), radius: 8, y: 2)
            case .materialClear:
                content
                    .background(.ultraThinMaterial, in: shape)
                    .background(theme.accent.opacity(0.16), in: shape)
                    .overlay {
                        shape.stroke(theme.rule.opacity(0.45), lineWidth: 0.5)
                    }
                    .shadow(color: .black.opacity(0.08), radius: 8, y: 2)
            case .material, .glass, .glassInteractive, .glassInteractiveTinted, .glassTinted, .glassClear:
                // Glass styles are unreachable without glass availability.
                content
                    .background(.ultraThinMaterial, in: shape)
                    .overlay {
                        shape.stroke(theme.rule.opacity(0.45), lineWidth: 0.5)
                    }
                    .shadow(color: .black.opacity(0.08), radius: 8, y: 2)
            }
        }
    }
}

extension View {
    func sillGlass<S: Shape>(in shape: S, interactive: Bool = false, clear: Bool = false, tint: Bool = false) -> some View {
        modifier(SillGlassModifier(shape: shape, interactive: interactive, clear: clear, tint: tint))
    }
}

extension WidgetSize {
    /// The widest a tile gets inside a screen. An Extra Large one at full
    /// width is taller than the space around it.
    var tileWidth: CGFloat {
        switch self {
        case .small: 220
        case .medium, .large: .infinity
        case .extraLarge: 260
        }
    }
}

struct SillWidgetTile: View {
    let design: WidgetDesign
    let size: WidgetSize
    var appearance: ColorScheme? = nil
    /// Live snapshot weather when available. Nil draws the sample weather.
    var weather: WeatherData? = nil
    /// Live snapshot health when available. Nil draws no health values.
    var health: HealthData? = nil
    /// Live snapshot web values when available. Nil draws no web values.
    var web: [String: JSONValue]? = nil
    /// Calendar, music, location and the other values read from the phone.
    var phone = PhoneValues()
    var designID: String? = nil
    /// Live button interaction state when available. Nil draws the defaults.
    var state: WidgetInteractionState? = nil
    /// Library tiles sit on the grouped background, where a white widget in
    /// light mode (or any widget in dark mode) can blend into it. The
    /// hairline does the separation in dark mode, where shadow vanishes;
    /// the soft shadow lifts the card in light mode. Preview and chat
    /// tiles keep the plain edge.
    var showsChrome: Bool = false
    var previewsTint = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.theme) private var theme

    var body: some View {
        GeometryReader { proxy in
            let radius = 22 * proxy.size.width / CGFloat(size.referenceWidth)
            // Clocks and countdowns tick here as they do on the Home Screen.
            TimelineView(.everyMinute) { tick in
                WidgetView(design: design, size: size, weather: weather, health: health, web: web, phone: phone, colorScheme: appearance ?? colorScheme, imageResolver: assetImageResolver(appGroup: Bundle.main.appGroupID), designID: designID, state: state, now: max(tick.date, .now))
                    .previewTinted(previewsTint)
            }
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
