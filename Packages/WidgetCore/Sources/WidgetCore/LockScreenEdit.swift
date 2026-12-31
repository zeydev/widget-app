import Foundation

extension WidgetChatState {
    /// Reject accessory requests before reserving a build, even on the first turn.
    /// A plain rectangle is still a medium Home Screen widget.
    public static func requestsLockScreen(_ prompt: String) -> Bool {
        let words = prompt.lowercased().split { !$0.isLetter }.joined(separator: " ")
        let phrase = " " + words + " "
        func mentions(_ text: String) -> Bool { phrase.contains(" \(text) ") }
        if mentions("lock screen") || mentions("lockscreen") { return true }
        if mentions("home screen") || mentions("homescreen") { return false }
        if mentions("rectangular accessory") || mentions("rectangle accessory") { return true }
        return ["circle", "circular", "round"].contains { shape in
            ["widget", "layout", "version", "accessory"].contains { mentions("\(shape) \($0)") }
        }
    }
}

extension WidgetDesign {
    /// Handle only explicit accessory edits. An unclear Lock Screen request
    /// must never fall through to whole-design regeneration.
    func lockScreenEdit(_ prompt: String) -> SampleWidgetGeneration.Result? {
        let tokens = prompt.lowercased().split { !$0.isLetter }.map(String.init)
        let words = Set(tokens)
        let phrase = " " + tokens.joined(separator: " ") + " "
        func mentions(_ text: String) -> Bool { phrase.contains(" \(text) ") }
        let lockScreenNamed = mentions("lock screen") || mentions("lockscreen")
        let homeNamed = mentions("home screen") || mentions("homescreen")
        // "Make the icon in this layout a circle" describes Home Screen art.
        // Only infer an accessory from a shape directly naming its surface.
        func namesSurface(_ shape: String) -> Bool {
            ["version", "layout", "accessory"].contains { mentions("\(shape) \($0)") }
        }
        let circleNamed = namesSurface("circular") || namesSurface("round") || namesSurface("circle")
        // A bare "rectangular version" is the medium Home Screen size. Home
        // Screen widgets are never circular, so a circular version stays here.
        let rectangleNamed = mentions("rectangular accessory") || mentions("rectangle accessory")
        guard lockScreenNamed || (!homeNamed && (circleNamed || rectangleNamed)) else { return nil }
        let circle = circleNamed || (lockScreenNamed && (words.contains("circular") ||
            words.contains("circle") || mentions("round widget") || mentions("round lock screen")))
        let rectangle = words.contains("rectangular") || words.contains("rectangle")

        let unclear = SampleWidgetGeneration.Result(
            design: self,
            reply: "Try one Lock Screen change at a time. Ask for the main value, an icon, a gauge, temperature or the automatic layout."
        )
        guard !homeNamed, !(circle && rectangle),
              words.isDisjoint(with: ["except", "instead", "inline", "rounding"]),
              !mentions("round the"), !mentions("round up"), !mentions("round down") else {
            return unclear
        }
        let families: [LockScreenFamily] = !circle && !rectangle ? LockScreenFamily.allCases
            : [circle ? .circular : .rectangular]

        let negations: Set<String> = ["no", "not", "remove", "hide", "without", "exclude", "don", "never"]
        let split = tokens.firstIndex(where: negations.contains) ?? tokens.endIndex
        let includes = Set(tokens[..<split])
        let excludes = Set(tokens[split...])
        guard excludes.isDisjoint(with: ["circle", "circular", "round", "rectangular", "rectangle"]) else {
            return unclear
        }
        let iconWords: Set<String> = ["symbol", "icon"]
        let tempWords: Set<String> = ["temperature", "temp"]
        let icon = !includes.isDisjoint(with: iconWords)
        let temp = !includes.isDisjoint(with: tempWords)
        let value = !includes.isDisjoint(with: ["value", "number", "hero"])
        let gauge = !includes.isDisjoint(with: ["ring", "gauge", "progress"])
        let focus: LockScreenFocus?
        if !includes.isDisjoint(with: ["reset", "automatic", "default"]) {
            focus = nil
        } else if !excludes.isEmpty && excludes.isDisjoint(with: iconWords.union(tempWords)) {
            return unclear
        } else if gauge {
            guard !icon && !temp && !value else { return unclear }
            focus = .gauge
        } else if temp {
            focus = icon ? .temperatureAndIcon : .temperature
        } else if value {
            focus = icon ? .valueAndIcon : .value
        } else if icon {
            focus = includes.contains("weather") ? .weatherIcon : .icon
        } else if !excludes.isDisjoint(with: iconWords) && excludes.isDisjoint(with: tempWords) {
            focus = .value
        } else {
            return unclear
        }

        if focus?.usesWeather == true, bindings?.weather == nil {
            return .init(design: self, reply: "This widget needs a weather source first. Set its weather place in widget detail or ask for live weather.")
        }
        var copy = self
        var choices = lockScreen ?? [:]
        for family in families { choices[family] = focus }
        copy.lockScreen = choices.isEmpty ? nil : choices
        guard focus == nil || families.allSatisfy({ copy.supports($0) }) else {
            return .init(design: self, reply: "This widget doesn't have that content. Try another Lock Screen focus.")
        }
        guard copy != self else {
            return .init(design: self, reply: "The Lock Screen already uses that layout.")
        }
        let target = families.count == 2 ? "both Lock Screen layouts" : "the \(families[0].rawValue) Lock Screen layout"
        return .init(design: copy, reply: "Updated \(target). Save to update placed widgets.")
    }
}
