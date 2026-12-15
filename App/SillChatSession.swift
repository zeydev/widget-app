import Foundation
import Observation
import SwiftUI
import WidgetCore

/// Observable wrapper around `WidgetChatState`. This class owns the prompt
/// binding, the generation task, and test-only failure and timing switches.
/// Turn handling, retry and stop rules, and save eligibility live in
/// `WidgetChatState` in WidgetCore, where they are unit tested.
@MainActor
@Observable
final class SillChatSession {
    let widgetID: String?
    let size: WidgetSize
    private let sizes: [WidgetSize]
    private let testOptions: SillUITestOptions
    private let generator: any WidgetGenerating
    @ObservationIgnored private var shouldFailOnce: Bool
    @ObservationIgnored private var generation: Task<Void, Never>?
    private var state: WidgetChatState

    var prompt: String
    var turns: [WidgetChatTurn] { state.turns }
    var design: WidgetDesign? { state.design }
    var isGenerating: Bool { state.isGenerating }
    var errorMessage: String? { state.errorMessage }

    var isEditing: Bool { widgetID != nil }
    var title: String { design?.name ?? "New widget" }
    var sizeLabel: String { sizes.count == WidgetSize.allCases.count ? "All three" : size.title }
    var hasChanges: Bool { state.hasChanges }
    var canSave: Bool { state.canSave }
    var completedTurns: [WidgetChatTurn] { state.completedTurns }

    init(
        choice: WidgetSizeChoice, prompt: String?, testOptions: SillUITestOptions,
        generator: (any WidgetGenerating)? = nil
    ) {
        widgetID = nil
        size = choice.initialSize
        sizes = choice.sizes
        state = WidgetChatState()
        self.prompt = prompt ?? ""
        self.testOptions = testOptions
        shouldFailOnce = testOptions.failOnce
        self.generator = generator ?? Self.sampleGenerator()
    }

    init(
        widget: SavedWidget, design: WidgetDesign, size: WidgetSize,
        testOptions: SillUITestOptions,
        generator: (any WidgetGenerating)? = nil
    ) {
        widgetID = widget.id
        state = WidgetChatState(original: design, turns: widget.chat ?? [])
        self.size = size
        sizes = WidgetSize.allCases.filter { design.layout(for: $0) != nil }
        prompt = ""
        self.testOptions = testOptions
        shouldFailOnce = testOptions.failOnce
        self.generator = generator ?? Self.sampleGenerator()
    }

    private static func sampleGenerator() -> SampleGenerationService {
        SampleGenerationService(sampleProvider: { kind in
            ExampleLibrary.design(kind: kind)
        })
    }

    func send() {
        guard let turn = state.send(prompt) else { return }
        prompt = ""
        generate(turn)
    }

    func retry() {
        guard let turn = state.retry() else { return }
        generate(turn)
    }

    func editFailedPrompt() {
        if let sentence = state.editFailedPrompt() { prompt = sentence }
    }

    func stop() {
        guard state.isGenerating else { return }
        generation?.cancel()
        generation = nil
        if let sentence = state.stop() { prompt = sentence }
    }

    private func generate(_ turn: WidgetChatTurn) {
        state.begin(turn)
        let delay: Duration = testOptions.slowGeneration ? .seconds(5) : .milliseconds(700)
        generation = Task { [weak self] in
            guard let self else { return }
            do {
                try await Task.sleep(for: delay)
                try Task.checkCancellation()
                await deliver(turn)
            } catch {}
        }
    }

    /// Streams the reply word by word, then lands the design. Until the
    /// design lands the previous design stays on screen, and saving stays
    /// off because `isGenerating` is still true.
    private func deliver(_ turn: WidgetChatTurn) async {
        guard state.inFlightTurnID == turn.id else { return }
        if shouldFailOnce {
            shouldFailOnce = false
            state.fail(ChatCompletion.interruptedMessage)
            generation = nil
            return
        }

        guard let result = generator.generate(
            prompt: turn.prompt, sizes: sizes, existing: state.design,
            now: .now, calendar: .current
        ) else {
            state.fail(ChatCompletion.missingSampleMessage)
            generation = nil
            return
        }

        var streamed = ""
        for word in result.reply.split(separator: " ") {
            streamed = streamed.isEmpty ? String(word) : "\(streamed) \(word)"
            guard state.inFlightTurnID == turn.id else { return }
            state.setStreamingReply(streamed, to: turn.id)
            do {
                try await Task.sleep(for: .milliseconds(35))
                try Task.checkCancellation()
            } catch {
                return
            }
        }

        guard state.inFlightTurnID == turn.id else { return }
        state.complete(turn.id, result: result)
        generation = nil
    }
}

struct SillUITestOptions {
    let enabled: Bool
    let keepLibrary: Bool
    let failOnce: Bool
    let slowGeneration: Bool
    /// Force Reduce Transparency on for UI tests. `simctl ui` has no
    /// reduce-transparency option on current runtimes, so the override
    /// is applied at the app level via the environment (TemplateApp).
    let reduceTransparency: Bool
    /// Force Reduce Motion on for UI tests, same mechanism as above.
    let reduceMotion: Bool

    init(arguments: [String] = ProcessInfo.processInfo.arguments) {
        #if DEBUG
        enabled = arguments.contains("-sill-ui-testing")
        #else
        enabled = false
        #endif
        keepLibrary = enabled && arguments.contains("-sill-ui-keep-library")
        failOnce = enabled && arguments.contains("-sill-ui-fail-once")
        slowGeneration = enabled && arguments.contains("-sill-ui-slow-generation")
        reduceTransparency = enabled && arguments.contains("-sill-ui-reduce-transparency")
        reduceMotion = enabled && arguments.contains("-sill-ui-reduce-motion")
    }
}

/// Test-only overrides: set true only under `-sill-ui-reduce-*` flags, else passthrough.
/// VERIFY: uses private writable `\._accessibilityReduce*` keypaths (public ones are read-only).
/// DEBUG-only in body so no private symbols ship in release.
struct AccessibilityOverrides: ViewModifier {
    let reduceTransparency: Bool
    let reduceMotion: Bool

    func body(content: Content) -> some View {
#if DEBUG
        if reduceTransparency && reduceMotion {
            content
                .environment(\._accessibilityReduceTransparency, true)
                .environment(\._accessibilityReduceMotion, true)
        } else if reduceTransparency {
            content
                .environment(\._accessibilityReduceTransparency, true)
        } else if reduceMotion {
            content
                .environment(\._accessibilityReduceMotion, true)
        } else {
            content
        }
#else
        content
#endif
    }
}
