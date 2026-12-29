import Foundation
import SharedStore

public enum LockScreenFamily: String, CaseIterable, Sendable {
    case rectangular, circular

    /// The layout a design can bring for this shape.
    public var size: WidgetSize { self == .rectangular ? .rectangular : .circular }

    /// Preserve publication order so the default is the newest compatible design.
    public func suggestions(in store: DesignStore) -> [PublishedDesignSummary] {
        guard let index = store.readIndex() else { return [] }
        return index.designs.filter { summary in
            guard let data = store.readDesign(id: summary.id),
                  let design = try? JSONDecoder().decode(WidgetDesign.self, from: data) else { return false }
            return design.supports(self)
        }
    }
}

/// These choices select existing content. They cannot introduce bindings or actions.
public enum LockScreenFocus: String, Codable, Sendable {
    case value, icon, valueAndIcon, gauge, temperature, temperatureAndIcon, weatherIcon

    var usesWeather: Bool { self == .temperature || self == .temperatureAndIcon || self == .weatherIcon }
}

struct LockScreenContent: Equatable {
    var value: String?
    var detail: String?
    var symbol: String?
    var progress: Double?
    var pairsIconWithValue = false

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
    let context: WidgetContext?
    let engine = ExpressionEngine()

    mutating func collect(_ node: Node) {
        let mods = node.modifiers
        if mods.opacity == 0 { return }
        if let context, let test = mods.ifExpr, !engine.evaluate(test, context: context).isTruthy { return }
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
        let result = context.map {
            engine.interpolate(source, context: $0.values, timeZone: $0.timeZone, now: $0.now, requireAllValues: true)
        } ?? source
        return result.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    func content(_ family: LockScreenFamily, focus: LockScreenFocus?) -> LockScreenContent {
        var result = LockScreenContent()
        result.pairsIconWithValue = focus == .valueAndIcon || focus == .temperatureAndIcon
        if focus?.usesWeather == true {
            guard !resolve("{{ weather.temp }}").isEmpty else { return result }
            // Whole degrees, like the Home Screen layouts: never 25.9° beside 26°.
            let temp = resolve("{{ round(weather.temp) }}")
            if focus != .weatherIcon { result.value = temp + "°" }
            if focus != .temperature { result.symbol = resolve("{{ weather.symbol }}") }
            return result
        }

        // Skip paragraphs and long headings before ranking by emphasis.
        // Templates have no known length until we get the live snapshot.
        let candidates = texts.filter { text, _ in
            (context == nil && text.contains("{{")) ||
                text.count <= (family == .circular ? 8 : 26) || LockScreenContent.compact(text) != nil
        }
        let readings = candidates.filter { $0.0.contains(where: \.isNumber) }
        let ranked = family == .circular && !readings.isEmpty ? readings : candidates
        let primary = ranked.max { $0.1 < $1.1 }
        // Never promote a decorative sun or stale advice when the main
        // reading is missing. An unrelated primary reading can still win.
        if let unavailableWeatherSize, unavailableWeatherSize >= (primary?.1 ?? 0),
           focus != .gauge, focus != .icon { return result }
        let hero = primary?.0
        if focus != .icon && focus != .gauge { result.value = hero }
        if focus == nil && family == .rectangular {
            result.detail = candidates.first { $0.0 != hero }?.0
        }
        // Keep the symbol as a last resort even when a circular value
        // looks short. The renderer makes the final decision in points.
        if focus == .icon || focus == .valueAndIcon || focus == nil {
            result.symbol = symbol
        }
        if focus == .valueAndIcon && (result.value == nil || result.symbol == nil) {
            return LockScreenContent()
        }
        if let progress, focus == .gauge || (focus == nil && result.symbol == nil) {
            if let context {
                if case let .number(n) = engine.evaluate(progress, context: context), n.isFinite {
                    result.progress = min(1, max(0, n))
                }
            } else {
                result.progress = 0 // Structural compatibility, before live data is available.
            }
        }
        return result
    }
}

extension WidgetDesign {
    /// Do not rely on new index metadata. Old publications have only Home Screen sizes.
    public func supports(_ family: LockScreenFamily) -> Bool {
        layouts[family.size] != nil || lockScreenContent(family, context: nil) != nil
    }

    func lockScreenContent(_ family: LockScreenFamily, context: WidgetContext?) -> LockScreenContent? {
        let focus = lockScreen?[family]
        if focus?.usesWeather == true, bindings?.weather == nil { return nil }
        // Start from the same layout for both shapes. Different Home Screen
        // sizes can use different expressions for a countdown or total.
        var labelFallback: LockScreenContent?
        for size in [WidgetSize.medium, .small, .large] {
            guard let root = layout(for: size) else { continue }
            var highlights = Highlights(hasWeatherBinding: bindings?.weather != nil, context: context)
            highlights.collect(root)
            let content = highlights.content(family, focus: focus)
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
