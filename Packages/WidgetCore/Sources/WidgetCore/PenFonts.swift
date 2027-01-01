import CoreText
import Foundation
import UIKit

/// The seven faces of the kit, all part of iOS. The same font measures a word
/// for the kit and draws it, so what fits there fits here.
enum PenFonts {
    static func font(_ face: String, size: Double, weight: Double) -> UIFont {
        let size = CGFloat(size)
        func named(_ names: [(Double, String)]) -> UIFont? {
            names.last { weight >= $0.0 }.flatMap { UIFont(name: $0.1, size: size) }
        }
        func system(_ design: UIFontDescriptor.SystemDesign) -> UIFont {
            let plain = UIFont.systemFont(ofSize: size, weight: Self.weight(weight))
            return plain.fontDescriptor.withDesign(design).map { UIFont(descriptor: $0, size: size) } ?? plain
        }
        switch face {
        case "rounded": return system(.rounded)
        case "serif": return system(.serif)
        case "mono": return system(.monospaced)
        case "condensed":
            return named([(0, "AvenirNextCondensed-Regular"), (450, "AvenirNextCondensed-Medium"), (550, "AvenirNextCondensed-DemiBold"), (650, "AvenirNextCondensed-Bold"), (750, "AvenirNextCondensed-Heavy")]) ?? system(.default)
        case "didot": return named([(0, "Didot"), (600, "Didot-Bold")]) ?? system(.serif)
        case "futura": return named([(0, "Futura-Medium"), (600, "Futura-Bold")]) ?? system(.default)
        default: return system(.default)
        }
    }

    private static func weight(_ css: Double) -> UIFont.Weight {
        switch css {
        case ..<250: .ultraLight
        case ..<350: .light
        case ..<450: .regular
        case ..<550: .medium
        case ..<650: .semibold
        case ..<750: .bold
        case ..<850: .heavy
        default: .black
        }
    }

    static func line(_ text: String, _ font: UIFont, tracking: Double = 0) -> CTLine {
        var attributes: [NSAttributedString.Key: Any] = [.font: font]
        if tracking != 0 { attributes[.kern] = tracking }
        return CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
    }

    static func width(_ text: String, face: String, size: Double, weight: Double) -> Double {
        CTLineGetTypographicBounds(line(text, font(face, size: size, weight: weight)), nil, nil, nil)
    }

    /// The letters as one outline with its baseline at zero. Nil when a letter
    /// has no outline, such as an emoji.
    static func outline(_ text: String, _ face: PenScene.Face) -> CGPath? {
        let letters = Self.line(text, Self.font(face.name, size: face.size, weight: face.weight), tracking: face.tracking)
        let out = CGMutablePath()
        for run in CTLineGetGlyphRuns(letters) as? [CTRun] ?? [] {
            let count = CTRunGetGlyphCount(run), all = CFRange(location: 0, length: 0)
            var glyphs = [CGGlyph](repeating: 0, count: count), places = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, all, &glyphs)
            CTRunGetPositions(run, all, &places)
            // The run's own font: a letter the face lacks comes from another one.
            guard let used = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName as String] else { return nil }
            let own = used as! CTFont
            if CTFontGetSymbolicTraits(own).contains(.traitColorGlyphs) { return nil }
            for (glyph, place) in zip(glyphs, places) {
                // Glyphs grow upward, the widget's units grow downward. A space has no outline.
                var flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: place.x, ty: -place.y)
                if let shape = CTFontCreatePathForGlyph(own, glyph, &flip) { out.addPath(shape) }
            }
        }
        return out
    }
}
