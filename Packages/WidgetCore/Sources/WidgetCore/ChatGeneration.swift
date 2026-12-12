import Foundation

// MARK: - Size choice

/// What the size picker hands to a new chat. `.all` builds one design with
/// every size layout so the preview can switch between them.
public enum WidgetSizeChoice: String, CaseIterable, Identifiable, Sendable {
    case small, medium, large, all

    public var id: Self { self }

    public var title: String {
        self == .all ? "All three" : initialSize.title
    }

    public var sizes: [WidgetSize] {
        self == .all ? WidgetSize.allCases : [initialSize]
    }

    public var initialSize: WidgetSize {
        switch self {
        case .small: .small
        case .large: .large
        case .medium, .all: .medium
        }
    }
}

// MARK: - Chat turns and state

public struct WidgetChatTurn: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let prompt: String
    public var reply: String?

    public init(prompt: String) {
        id = UUID()
        self.prompt = prompt
    }

    public init(id: UUID, prompt: String, reply: String? = nil) {
        self.id = id
        self.prompt = prompt
        self.reply = reply
    }
}

public enum ChatCompletion {
    public static let interruptedMessage =
        "The sample build was interrupted. Your sentence is kept, so you can try again."
    public static let missingSampleMessage =
        "Sill couldn't load this sample. Your sentence is kept."
}

/// Pure chat state for the create and edit flow. The App session owns the
/// observable wrapper, the generation task, and timing. Every transition
/// that decides what the transcript shows lives here so it can be unit
/// tested without a simulator.
public struct WidgetChatState {
    public private(set) var turns: [WidgetChatTurn] = []
    public private(set) var design: WidgetDesign?
    public private(set) var isGenerating = false
    public private(set) var errorMessage: String?
    public private(set) var inFlightTurnID: UUID?
    public let original: WidgetDesign?

    public init(
        original: WidgetDesign? = nil, design: WidgetDesign? = nil,
        turns: [WidgetChatTurn] = []
    ) {
        self.original = original
        self.design = design ?? original
        self.turns = turns
    }

    public var hasChanges: Bool { design != nil && design != original }
    public var canSave: Bool { hasChanges && !isGenerating && errorMessage == nil }
    public var completedTurns: [WidgetChatTurn] {
        turns.filter { $0.reply != nil && $0.id != inFlightTurnID }
    }

    @discardableResult
    public mutating func send(_ prompt: String) -> WidgetChatTurn? {
        let sentence = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isGenerating, !sentence.isEmpty else { return nil }
        if errorMessage != nil { _ = removeUnfinishedTurn() }
        let turn = WidgetChatTurn(prompt: String(sentence.prefix(500)))
        turns.append(turn)
        return turn
    }

    public mutating func begin(_ turn: WidgetChatTurn) {
        guard turns.last?.id == turn.id else { return }
        inFlightTurnID = turn.id
        isGenerating = true
        errorMessage = nil
    }

    @discardableResult
    public mutating func retry() -> WidgetChatTurn? {
        guard errorMessage != nil,
              let turn = turns.last, turn.id == inFlightTurnID else { return nil }
        errorMessage = nil
        isGenerating = true
        return turn
    }

    @discardableResult
    public mutating func editFailedPrompt() -> String? {
        guard errorMessage != nil else { return nil }
        let prompt = removeUnfinishedTurn()
        errorMessage = nil
        return prompt
    }

    @discardableResult
    public mutating func stop() -> String? {
        guard isGenerating else { return nil }
        isGenerating = false
        return removeUnfinishedTurn()
    }

    public mutating func setStreamingReply(_ reply: String, to turnID: UUID) {
        guard let index = turns.firstIndex(where: { $0.id == turnID }) else { return }
        turns[index].reply = reply
    }

    public mutating func complete(_ turnID: UUID, result: SampleWidgetGeneration.Result) {
        // `inFlightTurnID` must still name this turn: `fail` leaves it set,
        // so a success landing after a failure still completes the turn,
        // but once a completion (or stop/removal) has cleared it, a
        // duplicate or late callback is a no-op and cannot overwrite the
        // reply and design or clear a later error.
        guard turns.last?.id == turnID, inFlightTurnID == turnID else { return }
        design = result.design
        turns[turns.count - 1].reply = result.reply
        isGenerating = false
        inFlightTurnID = nil
        errorMessage = nil
    }

    public mutating func fail(_ message: String) {
        // `inFlightTurnID` stays set so retry and edit can find the
        // unfinished turn. `complete` and `removeUnfinishedTurn` clear it.
        errorMessage = message
        isGenerating = false
    }

    @discardableResult
    private mutating func removeUnfinishedTurn() -> String? {
        guard let last = turns.last, last.id == inFlightTurnID else { return nil }
        inFlightTurnID = nil
        return turns.removeLast().prompt
    }
}

// MARK: - Generation service seam

/// The seam between the chat UI and a design generator. The production
/// service replaces `SampleGenerationService` when it lands. The App
/// injects the sample lookup because the bundled designs live in the
/// app bundle, not in this package.
public protocol WidgetGenerating: Sendable {
    func generate(
        prompt: String, sizes: [WidgetSize], existing: WidgetDesign?,
        now: Date, calendar: Calendar
    ) -> SampleWidgetGeneration.Result?
}

public struct SampleGenerationService: WidgetGenerating {
    public typealias SampleProvider = @Sendable (SampleWidgetGeneration.SampleKind) -> WidgetDesign?

    private let sampleProvider: SampleProvider

    public init(sampleProvider: @escaping SampleProvider) {
        self.sampleProvider = sampleProvider
    }

    public func generate(
        prompt: String, sizes: [WidgetSize], existing: WidgetDesign?,
        now: Date, calendar: Calendar
    ) -> SampleWidgetGeneration.Result? {
        if let existing {
            return SampleWidgetGeneration.refine(existing, prompt: prompt)
        }
        guard let sample = sampleProvider(SampleWidgetGeneration.sampleKind(for: prompt)) else {
            return nil
        }
        return SampleWidgetGeneration.build(
            prompt: prompt, sample: sample, sizes: sizes, now: now, calendar: calendar
        )
    }
}
