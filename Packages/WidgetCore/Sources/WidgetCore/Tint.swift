import Foundation

/// A tinted or clear Home Screen drops every colour and keeps only how
/// see-through it is. These rules turn "stands out from its ground" into "solid",
/// so a filled bar still differs from its track.
struct RGBA: Equatable, Sendable {
    var red: Double
    var green: Double
    var blue: Double
    var alpha: Double = 1

    /// This colour painted over a solid one.
    func over(_ ground: RGBA) -> RGBA {
        func mix(_ top: Double, _ under: Double) -> Double { top * alpha + under * (1 - alpha) }
        return RGBA(red: mix(red, ground.red), green: mix(green, ground.green), blue: mix(blue, ground.blue))
    }

    static func average(_ colors: [RGBA]) -> RGBA? {
        guard !colors.isEmpty else { return nil }
        func mean(_ part: (RGBA) -> Double) -> Double { colors.map(part).reduce(0, +) / Double(colors.count) }
        return RGBA(red: mean(\.red), green: mean(\.green), blue: mean(\.blue), alpha: mean(\.alpha))
    }
}

struct Tint: Equatable, Sendable {
    /// What the colour is painted on.
    var ground: RGBA
    /// Words sit on top, and they are always solid, so this has to stay faint.
    var covered = false
    /// Another strong shape sits on top, such as a bar's fill on its track.
    var layered = false

    /// The opacity that stands in for a colour. Never more than its own.
    func opacity(of color: RGBA, atLeast floor: Double = 0) -> Double {
        let red = color.red - ground.red, green = color.green - ground.green, blue = color.blue - ground.blue
        let distance = ((red * red + green * green + blue * blue) / 3).squareRoot()
        // Half way across the colour cube already reads as a full contrast.
        // ponytail: two equally strong colours side by side still look the same.
        let step = min(1, distance / 0.5)
        let most = covered ? 0.35 : layered ? 0.4 : 1
        let least = covered ? 0.1 : 0.12
        let strength = least + (most - least) * step * step
        return min(color.alpha, max(floor, strength))
    }
}

extension Node {
    /// The first filled area this node paints, not counting its overlay.
    var firstFill: Fill? {
        if let background = modifiers.background { return background }
        switch self {
        case let .shape(fields, _): return fields.fill
        case let .path(fields, _): return fields.fill
        case let .vstack(fields, _): return fields.children.lazy.compactMap(\.firstFill).first
        case let .hstack(fields, _): return fields.children.lazy.compactMap(\.firstFill).first
        case let .zstack(fields, _): return fields.children.lazy.compactMap(\.firstFill).first
        default: return nil
        }
    }

    /// Text, icons and photos: what has to stay readable on a ground.
    var holdsContent: Bool {
        if modifiers.overlay?.holdsContent == true { return true }
        switch self {
        case .text, .image, .symbol, .button: return true
        case let .vstack(fields, _): return fields.children.contains(where: \.holdsContent)
        case let .hstack(fields, _): return fields.children.contains(where: \.holdsContent)
        case let .zstack(fields, _): return fields.children.contains(where: \.holdsContent)
        case let .foreach(fields, _): return fields.child.holdsContent
        default: return false
        }
    }
}
