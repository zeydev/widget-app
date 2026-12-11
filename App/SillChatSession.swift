import Foundation
import Observation
import WidgetCore

extension WidgetSize {
    var title: String { rawValue.capitalized }
}

enum WidgetSizeChoice: String, CaseIterable, Identifiable {
    case small, medium, large, all

    var id: Self { self }
    var title: String { self == .all ? "All three" : initialSize.title }
    var sizes: [WidgetSize] {
        self == .all ? WidgetSize.allCases : [initialSize]
    }
    var initialSize: WidgetSize {
        switch self {
        case .small: .small
        case .large: .large
        case .medium, .all: .medium
        }
    }
}

struct SillChatTurn: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    let prompt: String
    var reply: String?

    init(prompt: String) {
        id = UUID()
        self.prompt = prompt
    }
}

@MainActor
@Observable
final class SillChatSession {
    let widgetID: String?
    let size: WidgetSize
    private let sizes: [WidgetSize]
    private let original: WidgetDesign?
    private let testOptions: SillUITestOptions
    @ObservationIgnored private var shouldFailOnce: Bool
    @ObservationIgnored private var generation: Task<Void, Never>?

    var prompt: String
    private(set) var turns: [SillChatTurn]
    private(set) var design: WidgetDesign?
    private(set) var isGenerating = false
    private(set) var errorMessage: String?

    var isEditing: Bool { widgetID != nil }
    var title: String { design?.name ?? "New widget" }
    var sizeLabel: String { sizes.count == WidgetSize.allCases.count ? "All three" : size.title }
    var hasChanges: Bool { design != nil && design != original }
    var canSave: Bool { hasChanges && !isGenerating && errorMessage == nil }
    var completedTurns: [SillChatTurn] { turns.filter { $0.reply != nil } }

    init(choice: WidgetSizeChoice, prompt: String?, testOptions: SillUITestOptions) {
        widgetID = nil
        size = choice.initialSize
        sizes = choice.sizes
        original = nil
        design = nil
        self.prompt = prompt ?? ""
        turns = []
        self.testOptions = testOptions
        shouldFailOnce = testOptions.failOnce
    }

    init(widget: SavedWidget, design: WidgetDesign, size: WidgetSize, testOptions: SillUITestOptions) {
        widgetID = widget.id
        original = design
        self.design = design
        self.size = size
        sizes = WidgetSize.allCases.filter { design.layout(for: $0) != nil }
        prompt = ""
        turns = widget.chat ?? []
        self.testOptions = testOptions
        shouldFailOnce = testOptions.failOnce
    }

    func send() {
        let sentence = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isGenerating, !sentence.isEmpty else { return }
        if errorMessage != nil { removeUnfinishedTurn() }
        turns.append(SillChatTurn(prompt: String(sentence.prefix(500))))
        prompt = ""
        generate()
    }

    func retry() {
        guard errorMessage != nil else { return }
        generate()
    }

    func editFailedPrompt() {
        guard errorMessage != nil else { return }
        if let sentence = removeUnfinishedTurn() { prompt = sentence }
        errorMessage = nil
    }

    func stop() {
        guard isGenerating else { return }
        generation?.cancel()
        generation = nil
        isGenerating = false
        if let sentence = removeUnfinishedTurn() { prompt = sentence }
    }

    @discardableResult
    private func removeUnfinishedTurn() -> String? {
        guard let last = turns.last, last.reply == nil else { return nil }
        return turns.removeLast().prompt
    }

    private func generate() {
        guard let turn = turns.last, turn.reply == nil else { return }
        isGenerating = true
        errorMessage = nil
        let delay: Duration = testOptions.slowGeneration ? .seconds(5) : .milliseconds(700)
        generation = Task { [weak self] in
            do {
                try await Task.sleep(for: delay)
                try Task.checkCancellation()
                self?.complete(turn)
            } catch {}
        }
    }

    private func complete(_ turn: SillChatTurn) {
        guard turns.last?.id == turn.id else { return }
        defer {
            isGenerating = false
            generation = nil
        }

        if shouldFailOnce {
            shouldFailOnce = false
            errorMessage = "The sample build was interrupted. Your sentence is kept, so you can try again."
            return
        }

        let result: SampleWidgetGeneration.Result?
        if let design {
            result = SampleWidgetGeneration.refine(design, prompt: turn.prompt)
        } else {
            let id = SampleWidgetGeneration.sampleID(for: turn.prompt)
            if let sample = ExampleLibrary.load().first(where: { $0.id == id }) {
                result = SampleWidgetGeneration.build(
                    prompt: turn.prompt, sample: sample.design, sizes: sizes,
                    now: .now, calendar: .current
                )
            } else {
                result = nil
            }
        }
        guard let result else {
            errorMessage = "Sill couldn’t load this sample. Your sentence is kept."
            return
        }
        design = result.design
        turns[turns.count - 1].reply = result.reply
    }
}

struct SillUITestOptions {
    let enabled: Bool
    let keepLibrary: Bool
    let failOnce: Bool
    let slowGeneration: Bool

    init(arguments: [String] = ProcessInfo.processInfo.arguments) {
        #if DEBUG
        enabled = arguments.contains("-sill-ui-testing")
        #else
        enabled = false
        #endif
        keepLibrary = enabled && arguments.contains("-sill-ui-keep-library")
        failOnce = enabled && arguments.contains("-sill-ui-fail-once")
        slowGeneration = enabled && arguments.contains("-sill-ui-slow-generation")
    }
}
