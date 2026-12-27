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

    /// Offline samples support the common size phrases without a model.
    static func requestedSizes(_ prompt: String) -> [WidgetSize]? {
        let text = prompt.lowercased().replacingOccurrences(of: "-", with: " ")
        func matches(_ pattern: String) -> Bool {
            text.range(of: pattern, options: .regularExpression) != nil
        }
        guard !matches(#"\b(lock ?screen|inline|control|remove|delete|without|don['’]?t|never|rename|call it|name it|dark|darker|warm|warmer|blue)\b"#) else { return nil }
        if matches(#"\b(all|every|missing|remaining|other)( (three|3|missing|remaining|home screen))* sizes?\b|\ball (three|3)[.!?]*$"#) {
            return WidgetSize.allCases
        }
        guard !matches(#"\b(text|font|icon|button|photo|image|title|label|background|shape)\b"#),
              matches(#"\b(small|medium|large|square|wide|rectangle|rectangular)( (size|layout|widget|version|variant|too|please|one|as well)\b|[.!?]*$)"#) else { return nil }
        return WidgetSize.allCases.filter { size in
            switch size {
            case .small: matches(#"\b(small|square)\b"#)
            case .medium: matches(#"\b(medium|rectangle|rectangular|wide)\b"#)
            case .large: matches(#"\blarge\b"#)
            }
        }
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
