import Foundation
import SharedStore

public enum LockScreenFamily: String, CaseIterable, Sendable {
    case rectangular, circular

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
            let value = resolve(text.value)
            if !value.isEmpty, value != "°" {
                texts.append((text.uppercase == true ? value.uppercased() : value, text.font.size))
            }
        case .symbol(let image, _):
            let name = resolve(image.name)
            if symbol == nil, !name.isEmpty { symbol = name }
        case .ring(let ring, _): progress = progress ?? ring.progress
        default: break // No per-item scope, controls, photos or decorative geometry.
        }
        if let overlay = mods.overlay { collect(overlay) }
    }

    func resolve(_ source: String) -> String {
        let result = context.map { engine.interpolate(source, context: $0) } ?? source
        return result.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    func content(_ family: LockScreenFamily, focus: LockScreenFocus?) -> LockScreenContent {
        var result = LockScreenContent()
        if focus == .temperature || focus == .temperatureAndIcon || focus == .weatherIcon {
            let temp = resolve("{{ weather.temp }}")
            guard !temp.isEmpty else { return result }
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
        let hero = candidates.max { $0.1 < $1.1 }?.0
        if focus != .icon && focus != .gauge { result.value = hero }
        if focus == nil && family == .rectangular {
            result.detail = candidates.first { $0.0 != hero }?.0
        }
        if focus == .icon || focus == .valueAndIcon ||
            (focus == nil && (family == .rectangular || hero == nil)) {
            result.symbol = symbol
        }
        if focus == .valueAndIcon && (result.value == nil || result.symbol == nil) {
            return LockScreenContent()
        }
        if let progress, focus == .gauge || (focus == nil && result.isEmpty) {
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
        lockScreenContent(family, context: nil) != nil
    }

    func lockScreenContent(_ family: LockScreenFamily, context: WidgetContext?) -> LockScreenContent? {
        let focus = lockScreen?[family.rawValue]
        if focus == .temperature || focus == .weatherIcon || focus == .temperatureAndIcon {
            guard bindings?.weather != nil || layouts.values.contains(where: { root in
                var source = Highlights(context: nil)
                source.collect(root)
                return source.texts.contains { $0.0.lowercased().contains("weather.temp") }
            }) else { return nil }
        }
        let sizes: [WidgetSize] = family == .rectangular ? [.medium, .small, .large] : [.small, .medium, .large]
        for size in sizes {
            guard let root = layout(for: size) else { continue }
            var highlights = Highlights(context: context)
            highlights.collect(root)
            let content = highlights.content(family, focus: focus)
            if !content.isEmpty { return content }
        }
        return nil
    }

    /// A scoped request never goes through whole-design regeneration, even if
    /// the requested focus isn't available. Keep the other family untouched.
    static func isLockScreenRequest(_ prompt: String) -> Bool {
        let words = Set(prompt.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init))
        return words.contains("lockscreen") || words.isSuperset(of: ["lock", "screen"]) ||
            words.contains("accessory")
    }

    func lockScreenEdit(_ prompt: String) -> SampleWidgetGeneration.Result? {
        guard Self.isLockScreenRequest(prompt) else { return nil }
        let words = Set(prompt.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init))
        let circle = !words.isDisjoint(with: ["circle", "circular", "round"])
        let rectangle = !words.isDisjoint(with: ["rectangle", "rectangular"])
        let families = LockScreenFamily.allCases.filter {
            circle == rectangle || ($0 == .circular ? circle : rectangle)
        }
        let excludeIcon = ["without the icon", "without an icon", "no icon", "hide the icon"]
            .contains { prompt.lowercased().contains($0) }
        let icon = !excludeIcon && !words.isDisjoint(with: ["symbol", "icon"])
        let temp = !words.isDisjoint(with: ["temperature", "temp"])
        let value = !words.isDisjoint(with: ["value", "number", "hero"])
        let focus: LockScreenFocus?
        if !words.isDisjoint(with: ["reset", "automatic", "default"]) {
            focus = nil
        } else if temp || (icon && words.contains("weather")) {
            focus = temp ? (icon ? .temperatureAndIcon : .temperature) : .weatherIcon
        } else if value || icon {
            focus = value ? (icon ? .valueAndIcon : .value) : .icon
        } else if !words.isDisjoint(with: ["ring", "gauge", "progress"]) {
            focus = .gauge
        } else {
            return .init(design: self, reply: "Try asking for the main value, an icon, a gauge or the automatic Lock Screen layout.")
        }
        var copy = self
        var choices = lockScreen ?? [:]
        for family in families { choices[family.rawValue] = focus }
        copy.lockScreen = choices.isEmpty ? nil : choices
        guard focus == nil || families.allSatisfy({ copy.supports($0) }) else {
            return .init(design: self, reply: "This widget doesn't have that content. Try another Lock Screen focus.")
        }
        return .init(design: copy, reply: "Updated the \(families.map(\.rawValue).joined(separator: " and ")) Lock Screen layout. Save to update placed widgets.")
    }
}
