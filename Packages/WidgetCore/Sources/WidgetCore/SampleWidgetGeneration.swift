import Foundation

/// The offline generator reuses checked designs while the production service is pending.
public enum SampleWidgetGeneration {
    public struct Result: Sendable, Equatable {
        public let design: WidgetDesign
        public let reply: String

        public init(design: WidgetDesign, reply: String) {
            self.design = design
            self.reply = reply
        }
    }

    /// The bundled sample a prompt maps to. The raw value is the sample
    /// file name without its extension.
    public enum SampleKind: String, Sendable, Equatable, CaseIterable {
        case mountTam = "mount-tam"
        case moon
        case countdown
        case weather
        case sunsetScene = "sunset-scene"
        case focus
        case note
    }

    public static func sampleKind(for prompt: String) -> SampleKind {
        let words = prompt.lowercased()
        switch words {
        case let text where text.contains("sunrise") || text.contains("mount tam"):
            return .mountTam
        case let text where text.contains("moon"):
            return .moon
        case let text where text.contains("countdown") || text.contains("weekend"):
            return .countdown
        case let text where text.contains("weather"):
            return .weather
        case let text where text.contains("tide") || text.contains("sunset"):
            return .sunsetScene
        case let text where text.contains("focus"):
            return .focus
        default:
            return .note
        }
    }

    public static func build(
        prompt: String, sample: WidgetDesign, sizes: [WidgetSize],
        now: Date, calendar: Calendar
    ) -> Result? {
        var design = sample
        design.layouts = sample.layouts.filter { sizes.contains($0.key) }
        guard !sizes.isEmpty, design.layouts.count == sizes.count else { return nil }

        let prompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        switch sampleKind(for: prompt) {
        case .mountTam:
            return Result(design: design, reply: "Here's a sunrise tile for Mount Tam with a sample forecast.")
        case .countdown:
            let weekend = prompt.localizedCaseInsensitiveContains("weekend")
            let title = weekend ? "Weekend countdown" : "Countdown"
            let date = (weekend ? calendar.nextWeekend(startingAfter: now)?.start : nil)
                ?? calendar.date(byAdding: .day, value: 7, to: now) ?? now
            let formatter = ISO8601DateFormatter()
            design.name = title
            var bindings = design.bindings ?? Bindings()
            bindings.countdown = CountdownBinding(target: formatter.string(from: date))
            design.bindings = bindings
            if case let .object(data) = design.data {
                var values = data
                values["trip"] = .string(weekend ? "Weekend" : "My countdown")
                design.data = .object(values)
            }
            return Result(
                design: design,
                reply: weekend ? "Here's a countdown to the next weekend." : "Here's a sample seven-day countdown."
            )
        case .note:
            let description = String(prompt.prefix(120))
            let isClass = prompt.localizedCaseInsensitiveContains("class")
            design.name = isClass ? "My next class" : "My note"
            design.data = .object([
                "title": .string(isClass ? "Chemistry" : description),
                "lines": .array([.string(isClass ? "8:30 AM · Room 214" : description)]),
                "note": .string(isClass ? "Sample schedule" : ""),
            ])
            return Result(
                design: design,
                reply: isClass ? "Here's a sample card for your next class." : "I used your sentence to make a note widget."
            )
        default:
            return Result(design: design, reply: "Here's a sample design for your Home Screen.")
        }
    }

    /// Recognize layout requests before adding instructions for ordinary edits.
    public static func requestedSizes(_ prompt: String) -> [WidgetSize]? {
        var text = prompt.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        func replace(_ pattern: String, _ replacement: String = "") {
            text = text.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        }
        func matches(_ pattern: String) -> Bool {
            text.range(of: pattern, options: .regularExpression) != nil
        }
        replace(#"[’']"#)
        replace(#"[-\s]+"#, " ")
        // One word, so "large" inside it never matches on its own.
        replace(#"\b(?:(?:extra|x) ?large|xl|full (?:page|screen))(?: (?:portrait|rectangle|rectangular|square|wide))?\b"#, "extralarge")
        guard !matches(#"\b(lock ?screen|inline|control widgets?|dont|never|remove|delete)\b"#) else { return nil }
        replace(#"\b(?:not|without|but keep|while keeping|and keep|keeping)\b.*$"#)
        guard !matches(#"\b(?:large|small) (?:rectangle|rectangular|wide)\b"#) else { return nil }
        if matches(#"\b(?:widget|layout|version|variant|another one)\b"#) {
            replace(#"\b(rectangle|rectangular|square) shape\b"#, "$1")
        }
        replace(#"[,.!? ]+$"#)
        replace(#"(?: (?:please|too|as well|also))+$"#)
        replace(#" of (?:it|(?:this|that|the same)(?: widget)?)$"#)
        replace(#"\b(large|small) square\b"#, "$1")
        replace(#"\b(wide|rectangle|rectangular)\b"#, "medium")
        replace(#"\bsquare\b"#, "small")
        replace(#"^(?:(?:ok(?:ay)?,?|also|please|can (?:i|you|we)|could (?:i|you|we)|would you|i(?:d)? (?:like|want|need)) +)+"#)
        replace(#"^(?:add|make|create|generate|give|build|support|include|do|get|have|show|also)\b *"#)
        replace(#"^(?:(?:me|also|it|this|that is|that|widget|available|another|one|thats|in|for|as|a|an|the|same|both|version|layout|size) +)+"#)
        // "All sizes and extra large" is the one way to ask for all four.
        let plusExtraLarge = #" (?:and|plus|including|with) (?:(?:an|the) )?extralarge$"#
        let named = matches(plusExtraLarge)
        let before = text
        replace(plusExtraLarge)
        if matches(#"^(?:all|every|remaining|missing|other)(?: (?:the|three|3|missing|remaining|home screen))* sizes?$|^all (?:three|3)$"#) {
            return named ? WidgetSize.allCases : WidgetSize.standard
        }
        text = before
        guard matches(#"^(small|medium|large|extralarge)\b"#) else { return nil }
        let sizes = WidgetSize.allCases.filter { matches("\\b\($0.rawValue.lowercased())\\b") }
        replace(#"\b(?:small|medium|large|extralarge|and|or|a|one|versions?|variants?|layouts?|sizes?|widgets?|too|also|as well|please|format|option|home screen)\b|[ ,&/]"#)
        return text.isEmpty ? sizes : nil
    }

    public static func refine(_ original: WidgetDesign, prompt: String) -> Result {
        var design = original
        let words = prompt.lowercased()
        let namePrefixes = ["call it ", "name it ", "rename it to "]
        if let prefix = namePrefixes.first(where: { words.hasPrefix($0) }) {
            let name = prompt.dropFirst(prefix.count)
                .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"“”.!?")))
            if !name.isEmpty {
                design.name = String(name.prefix(60))
                return Result(design: design, reply: "I renamed it to \(design.name).")
            }
        }

        var light = design.palette ?? [:]
        var dark = design.paletteDark ?? light
        if words.contains("dark") {
            light.merge(dark) { _, new in new }
            light.merge(["ground": "#141E36", "ink": "#FFFFFF", "muted": "#CED7ED"]) { _, new in new }
        } else if words.contains("warm") {
            light.merge([
                "ground": "#FBDDC7", "horizon": "#FFE8CA", "ink": "#261D18",
                "muted": "#634835", "accent": "#944023",
            ]) { _, new in new }
            dark.merge(["ground": "#35201D", "accent": "#FFD1A9"]) { _, new in new }
        } else if words.contains("blue") {
            light["accent"] = "#2447F9"
            dark["accent"] = "#9BAAFF"
        } else {
            return Result(
                design: original,
                reply: "In this sample, you can rename the widget or ask for a darker, warmer, or blue palette."
            )
        }
        design.palette = light
        design.paletteDark = dark
        return Result(design: design, reply: "I updated the palette. You can see the change in the preview.")
    }
}
