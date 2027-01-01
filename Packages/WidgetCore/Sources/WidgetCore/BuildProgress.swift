import Foundation

// MARK: - Visible build steps

/// One line of the "what is Sill doing" list in the chat.
public struct BuildStep: Identifiable, Equatable, Sendable {
    public enum Status: String, Sendable { case running, done, failed }

    public let id: String
    public var label: String
    public var status: Status

    public init(id: String, label: String, status: Status) {
        self.id = id
        self.label = label
        self.status = status
    }
}

/// Turns the generation stream into steps a person can follow. The design
/// itself streams as raw JSON, so its text is never shown.
public struct BuildProgress: Equatable, Sendable {
    public private(set) var steps: [BuildStep] = []
    /// What no live source could supply, in the model's words.
    public private(set) var missing: String?

    /// One sentence about a choice made for the person, such as another source.
    public private(set) var note: String?

    private static let lookupID = "data"
    private static let noteID = "data-note"
    private static let missingID = "data-missing"
    private static let missingPrefix = "No live source: "

    public init() {}

    public var current: BuildStep? { steps.last { $0.status == .running } }

    public mutating func apply(_ event: RemoteGenerationEvent) {
        switch event {
        case let .step(id, label, status):
            if id == Self.noteID {
                // It belongs in the reply, not in the list of steps.
                note = label
                return
            }
            if id == Self.missingID {
                missing = label.hasPrefix(Self.missingPrefix)
                    ? String(label.dropFirst(Self.missingPrefix.count)) : label
            }
            // Once single lookups are listed, the umbrella step adds nothing.
            if id == Self.lookupID, steps.contains(where: { $0.id.hasPrefix("tool-") }) {
                steps.removeAll { $0.id == Self.lookupID }
            } else {
                set(BuildStep(id: id, label: label, status: status))
            }
            // The first design text takes a while, so say what comes next.
            if status != .running, id == Self.lookupID || id == Self.missingID {
                begin("design", "Designing the widget")
            }
        case let .tool(id, name, detail, status):
            steps.removeAll { $0.id == Self.lookupID }
            let label = detail.map { "\(name): \($0)" } ?? name
            // Two reads of one site are one line to a person.
            steps.removeAll { $0.id != id && $0.label == label }
            set(BuildStep(id: id, label: label, status: status))
            if current == nil {
                steps.append(BuildStep(id: Self.lookupID, label: "Thinking about what came back", status: .running))
            }
        case .delta:
            if current == nil { set(BuildStep(id: "design", label: "Designing the widget", status: .running)) }
        case let .checked(ok):
            finishRunning(as: .done)
            set(BuildStep(id: "check", label: ok ? "Checked the layout and data" : "Found problems to fix", status: .done))
        case .repair:
            begin("repair", "Fixing what the check found")
        case .renderRequest, .penRequest:
            begin("look", "Looking at it the way your iPhone draws it")
        case .revise:
            begin("revise", "Polishing the design")
        case .judge:
            finishRunning(as: .done)
            set(BuildStep(id: "judge", label: "Picked the best version", status: .done))
        case .done:
            finishRunning(as: .done)
        case .error:
            finishRunning(as: .failed)
        case .partial, .values, .picture, .ask, .other:
            break
        }
    }

    private mutating func begin(_ id: String, _ label: String) {
        finishRunning(as: .done)
        // A repeated phase moves to the end instead of updating an old row.
        steps.removeAll { $0.id == id }
        steps.append(BuildStep(id: id, label: label, status: .running))
    }

    private mutating func set(_ step: BuildStep) {
        if let index = steps.firstIndex(where: { $0.id == step.id }) {
            steps[index] = step
        } else {
            steps.append(step)
        }
    }

    private mutating func finishRunning(as status: BuildStep.Status) {
        for index in steps.indices where steps[index].status == .running {
            steps[index].status = status
        }
    }
}

// MARK: - Closing message

/// The chat message for a finished build. It says where live values come
/// from, what still needs permission, and what could not be found.
public enum BuildReply {
    public static func text(design: WidgetDesign, isEdit: Bool, missing: String? = nil, note: String? = nil, pictureCredit: String? = nil) -> String {
        let name = design.name.isEmpty ? "Your widget" : design.name
        var parts = [isEdit ? "\(name) is updated." : "\(name) is ready."]
        if let note, !note.isEmpty { parts.append(note) }
        if let pictureCredit, design.referencedAssetIDs.contains(WidgetDesign.attachedRef) {
            parts.append("Picture: \(pictureCredit).")
        }
        let bindings = design.bindings
        if let weather = bindings?.weather {
            parts.append(weather.followsLocation == true
                ? "The weather follows you, so your approximate location goes to Open-Meteo, the weather service."
                : "The weather for \(weather.place) is live from Open-Meteo.")
        }
        if let web = bindings?.web {
            let every = interval(web.refreshMinutes)
            // A private snapshot link names Sill's own server, not a source.
            if let url = URL(string: web.url), let host = url.host, !url.path.contains("/source/") {
                parts.append("Live values come from \(host) and refresh about every \(every).")
            } else {
                parts.append("Live values refresh about every \(every).")
            }
        }
        let access = permissions(bindings)
        if !access.isEmpty {
            parts.append("It reads \(ListFormatter.localizedString(byJoining: access)) on this iPhone.")
        }
        if let missing, !missing.isEmpty {
            let what = missing.trimmingCharacters(in: CharacterSet(charactersIn: ". \n"))
            parts.append("I couldn't find a live source for this: \(what). That part stays blank instead of showing a made-up value.")
        }
        return parts.joined(separator: " ")
    }

    private static func interval(_ minutes: Int) -> String {
        switch minutes {
        case ..<60: "\(minutes) minutes"
        case ..<120: "hour"
        case ..<1440: "\(minutes / 60) hours"
        default: "day"
        }
    }

    private static func permissions(_ bindings: Bindings?) -> [String] {
        guard let bindings else { return [] }
        var names: [String] = []
        if bindings.health != nil { names.append("Health") }
        if bindings.calendar != nil { names.append("Calendar") }
        if bindings.reminders != nil { names.append("Reminders") }
        if bindings.location != nil { names.append("Location") }
        if bindings.contacts != nil { names.append("Contacts") }
        if bindings.photos != nil { names.append("Photos") }
        if bindings.motion != nil { names.append("Motion") }
        if bindings.focus != nil { names.append("Focus") }
        if bindings.music != nil { names.append("Music") }
        if bindings.home != nil { names.append("Home") }
        return names
    }
}
