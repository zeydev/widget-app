import Foundation

public enum LockScreenFamily: String, CaseIterable, Sendable {
    case rectangular, circular
}

struct LockScreenContent: Equatable {
    var value: String?
    var detail: String?
    var symbol: String?
    var progress: Double?

    /// Keep complete numbers available to VoiceOver even when a narrow slot
    /// needs a shorter visual representation.
    static func compact(_ value: String) -> String? {
        guard let number = Double(value), number.isFinite, abs(number) >= 1000 else { return nil }
        return number.formatted(.number.notation(.compactName).precision(.significantDigits(1...3)))
    }

    var isEmpty: Bool { value == nil && symbol == nil && progress == nil }
}

private struct Highlights {
    var texts: [(String, Double)] = []
    var symbol: String?
    var progress: String?
    var unavailableWeatherSize: Double?
    let hasWeatherBinding: Bool
    let context: WidgetContext
    let engine = ExpressionEngine()

    mutating func collect(_ node: Node) {
        let mods = node.modifiers
        if mods.opacity == 0 { return }
        if let test = mods.ifExpr, !engine.evaluate(test, context: context).isTruthy { return }
        switch node {
        case .vstack(let stack, _): for child in stack.children { collect(child) }
        case .hstack(let stack, _): for child in stack.children { collect(child) }
        case .zstack(let stack, _): for child in stack.children { collect(child) }
        case .text(let text, _):
            if text.value.contains("{{"), text.value.contains("weather."),
               !hasWeatherBinding || resolve("{{ weather.temp }}").isEmpty {
                unavailableWeatherSize = max(unavailableWeatherSize ?? 0, text.font.size)
                return
            }
            let value = resolve(text.value)
            if !value.isEmpty, value != "°" {
                texts.append((text.uppercase == true ? value.uppercased() : value, text.font.size))
            }
        case .symbol(let image, _):
            if image.name.contains("weather."), !hasWeatherBinding || resolve("{{ weather.temp }}").isEmpty {
                return
            }
            let name = resolve(image.name)
            if symbol == nil, !name.isEmpty { symbol = name }
        case .ring(let ring, _): progress = progress ?? ring.progress
        default: break // No per-item scope, controls, photos or decorative geometry.
        }
        if let overlay = mods.overlay { collect(overlay) }
    }

    func resolve(_ source: String) -> String {
        let result = engine.interpolate(source, context: context.values, timeZone: context.timeZone, now: context.now, requireAllValues: true)
        return result.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    func content(_ family: LockScreenFamily) -> LockScreenContent {
        var result = LockScreenContent()
        // Skip paragraphs and long headings before ranking by emphasis.
        let candidates = texts.filter { text, _ in
            text.count <= (family == .circular ? 8 : 26) || LockScreenContent.compact(text) != nil
        }
        let readings = candidates.filter { $0.0.contains(where: \.isNumber) }
        let ranked = family == .circular && !readings.isEmpty ? readings : candidates
        let primary = ranked.max { $0.1 < $1.1 }
        // Never promote a decorative sun or stale advice when the main
        // reading is missing. An unrelated primary reading can still win.
        if let unavailableWeatherSize, unavailableWeatherSize >= (primary?.1 ?? 0) { return result }
        let hero = primary?.0
        result.value = hero
        if family == .rectangular {
            result.detail = candidates.first { $0.0 != hero }?.0
        }
        result.symbol = symbol
        if let progress, result.symbol == nil,
           case let .number(n) = engine.evaluate(progress, context: context), n.isFinite {
            result.progress = min(1, max(0, n))
        }
        return result
    }
}

extension WidgetDesign {
    func lockScreenContent(_ family: LockScreenFamily, context: WidgetContext) -> LockScreenContent? {
        // Start from the same layout for both shapes. Different Home Screen
        // sizes can use different expressions for a countdown or total.
        var labelFallback: LockScreenContent?
        for size in [WidgetSize.medium, .small, .large] {
            guard let root = layout(for: size) else { continue }
            var highlights = Highlights(hasWeatherBinding: bindings?.weather != nil, context: context)
            highlights.collect(root)
            let content = highlights.content(family)
            guard !content.isEmpty else { continue }
            // A short heading like WATER can fit while its reading is too
            // long. Check the other sizes for a compact reading first.
            if family == .circular, let value = content.value, !value.contains(where: \.isNumber),
               content.symbol == nil, content.progress == nil {
                labelFallback = labelFallback ?? content
                continue
            }
            return content
        }
        return labelFallback
    }
}
