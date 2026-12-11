import Foundation

/// The offline generator reuses checked designs while the production service is pending.
public enum SampleWidgetGeneration {
    public struct Result: Sendable, Equatable {
        public let design: WidgetDesign
        public let reply: String
    }

    public static func sampleID(for prompt: String) -> String {
        let words = prompt.lowercased()
        switch words {
        case let text where text.contains("sunrise") || text.contains("mount tam"):
            return "mount-tam"
        case let text where text.contains("moon"):
            return "moon"
        case let text where text.contains("countdown") || text.contains("weekend"):
            return "countdown"
        case let text where text.contains("weather"):
            return "weather"
        case let text where text.contains("tide") || text.contains("sunset"):
            return "sunset-scene"
        case let text where text.contains("focus"):
            return "focus"
        default:
            return "note"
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
        switch sampleID(for: prompt) {
        case "mount-tam":
            return Result(design: design, reply: "Here’s a sunrise tile for Mount Tam with a sample forecast.")
        case "countdown":
            let weekend = prompt.localizedCaseInsensitiveContains("weekend")
            let title = weekend ? "Weekend countdown" : "Countdown"
            let date = (weekend ? calendar.nextWeekend(startingAfter: now)?.start : nil)
                ?? now.addingTimeInterval(7 * 86_400)
            let formatter = ISO8601DateFormatter()
            design.name = title
            design.bindings = Bindings(countdown: CountdownBinding(target: formatter.string(from: date)))
            if case let .object(data) = design.data {
                var values = data
                values["trip"] = .string(weekend ? "Weekend" : "My countdown")
                design.data = .object(values)
            }
            return Result(
                design: design,
                reply: weekend ? "Here’s a countdown to the next weekend." : "Here’s a sample seven-day countdown."
            )
        case "note":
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
                reply: isClass ? "Here’s a sample card for your next class." : "I used your sentence to make a note widget."
            )
        default:
            return Result(design: design, reply: "Here’s a sample design for your Home Screen.")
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
