/// Resolved visual style for a glass-like surface.
///
/// Pure decision type: `resolve` maps accessibility, availability, and
/// presentation inputs to exactly one style, so callers switch on the result
/// instead of re-deriving precedence at every call site. It holds no SwiftUI
/// types and makes no availability checks itself; the caller supplies
/// `isGlassAvailable` (for example the result of `#available(iOS 26, *)`).
public enum GlassSurfaceStyle: Equatable, Sendable {
    /// Opaque surface. Wins whenever Reduce Transparency is on, on every OS.
    case opaqueSurface
    /// Opaque surface with a light accent wash. Reduce Transparency on the
    /// glass-available path with tint requested (not interactive).
    case opaqueTintedSurface
    /// Opaque surface with a strong accent wash. Reduce Transparency on
    /// the glass-available path with tint requested for a touch target.
    case opaqueTintedSurfaceInteractive
    /// Regular glass, not interactive, not tinted (glass available).
    case glass
    /// Regular interactive glass, not tinted (glass available).
    case glassInteractive
    /// Regular interactive glass with a strong tint (glass available).
    case glassInteractiveTinted
    /// Regular glass with a light tint, not interactive (glass available).
    case glassTinted
    /// Clear glass, not interactive (glass available).
    case glassClear
    /// Plain material, not tinted (glass unavailable).
    case material
    /// Material with a light tint wash, not interactive (glass unavailable).
    case materialTinted
    /// Material with a stronger tint wash for touch targets (glass unavailable).
    case materialTintedInteractive
    /// Material with a clear-style wash, not tinted (glass unavailable).
    case materialClear

    /// Maps the inputs to a style, in precedence order:
    /// 1. `reduceTransparency` always yields an opaque style: plain
    ///    `opaqueSurface`, except on the glass-available path with tint
    ///    requested, where the accent wash is kept over the surface
    ///    (interactive strength for touch targets).
    /// 2. With glass available, interactive beats clear, and clear beats tint.
    /// 3. Without glass, tint beats clear.
    ///
    /// This preserves the rendering of `SillGlassModifier` on current
    /// main (glass branch: interactive, then clear, then tint; material
    /// branch: tint, then clear; Reduce Transparency: opaque everywhere,
    /// tint wash only when glass is available).
    public static func resolve(
        reduceTransparency: Bool,
        isGlassAvailable: Bool,
        interactive: Bool,
        clear: Bool,
        tint: Bool
    ) -> GlassSurfaceStyle {
        if reduceTransparency {
            if isGlassAvailable && tint {
                return interactive ? .opaqueTintedSurfaceInteractive : .opaqueTintedSurface
            }
            return .opaqueSurface
        }
        if isGlassAvailable {
            if interactive && tint {
                return .glassInteractiveTinted
            }
            if interactive {
                return .glassInteractive
            }
            if clear {
                return .glassClear
            }
            if tint {
                return .glassTinted
            }
            return .glass
        }
        if tint {
            return interactive ? .materialTintedInteractive : .materialTinted
        }
        if clear {
            return .materialClear
        }
        return .material
    }
}
