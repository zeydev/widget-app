import Foundation
import XCTest
@testable import WidgetCore

final class WidgetChatStateTests: XCTestCase {
    @MainActor
    func testFirstPresentationClaimsStartersEvenIfAbandoned() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertTrue(CreationChatHistory.open("first", testing: false, defaults: defaults))
        XCTAssertTrue(CreationChatHistory.open("first", testing: false, defaults: defaults))
        let reopened = try XCTUnwrap(UserDefaults(suiteName: suite))
        XCTAssertFalse(CreationChatHistory.open("second", testing: false, defaults: reopened))
        XCTAssertTrue(CreationChatHistory.open("fixture", testing: true, defaults: reopened))
        XCTAssertFalse(CreationChatHistory.open("third", testing: false, defaults: reopened))
    }

    @MainActor
    func testExistingWidgetOrRecoveredDraftConsumesStartersOnUpgrade() throws {
        for hasWidget in [true, false] {
            let suite = UUID().uuidString
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            defaults.set(hasWidget, forKey: "sill.hasEverHadWidget")
            XCTAssertFalse(CreationChatHistory.open("existing", testing: false, existing: !hasWidget, defaults: defaults))
            defaults.removeObject(forKey: "sill.hasEverHadWidget")
            XCTAssertFalse(CreationChatHistory.open("new", testing: false, defaults: defaults))
        }
    }

    func testOnboardingRecognizesHostedAndBridgeSnapshotsWithoutBlockingPublicData() {
        func snapshot(_ url: String) -> Bool {
            WebBinding(url: url, mappings: [:], refreshMinutes: 30).isSillSnapshot
        }
        XCTAssertTrue(snapshot("https://example.com/functions/v1/widget-source/token"))
        XCTAssertTrue(snapshot("https://bridge.test/source/01234567890123456789012345678901"))
        XCTAssertFalse(snapshot("https://example.com/source/weather"))
    }

    func testOnlyHostedOnboardingRequestsAskForPreviewAllowance() throws {
        let url = try XCTUnwrap(URL(string: "https://example.com"))
        let hosted = LocalBridgeGenerationService(functionsURL: url, accessToken: { "t" }) { _, _, _ in [] }
        let bridge = LocalBridgeGenerationService(baseURL: url, token: "t") { _, _, _ in [] }
        var chat = ChatRequest(prompt: "Countdown", answers: [])
        func flag(_ service: LocalBridgeGenerationService) throws -> Bool? {
            let data = try service.encodeBody(mode: "create", chat: chat, sizes: [.small], existing: nil)
            let body = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            let supports = try XCTUnwrap(body["supports"] as? [String])
            let onboarding = chat.isOnboarding == true || chat.onboardingPreview == true
            XCTAssertEqual(supports.contains("connectorCards"), !onboarding)
            XCTAssertEqual(supports.contains("noConnectors"), onboarding)
            return body["onboardingPreview"] as? Bool
        }
        XCTAssertNil(try flag(hosted))
        XCTAssertNil(try flag(bridge))
        chat.isOnboarding = true
        XCTAssertNil(try flag(hosted))
        XCTAssertNil(try flag(bridge))
        chat.isOnboarding = nil
        chat.onboardingPreview = true
        XCTAssertEqual(try flag(hosted), true)
        XCTAssertNil(try flag(bridge))
    }

    func testMixedSelectionOnlyAddsExplicitSizesAndAlwaysKeepsAPreview() {
        var selection = WidgetSizeSelection()
        selection.pick(.small)
        selection.toggleMixing()
        XCTAssertEqual(selection.sizes, [.small])
        selection.pick(.extraLarge)
        XCTAssertEqual(selection.sizes, [.small, .extraLarge])
        selection.pick(.large)
        selection.pick(.medium)
        XCTAssertEqual(selection.sizes, [.small, .medium, .large, .extraLarge])
        selection.pick(.small)
        XCTAssertEqual(selection.primary, .medium)
        selection.pick(.medium)
        selection.pick(.large)
        selection.pick(.extraLarge)
        XCTAssertEqual(selection.sizes, [.extraLarge])
        XCTAssertEqual(selection.primary, .extraLarge)
        selection.pick(.small)
        selection.toggleMixing()
        XCTAssertEqual(selection.sizes, [.extraLarge])
        selection.pick(.large)
        XCTAssertEqual(selection.sizes, [.large])
    }

    func testSizeChoiceSizing() {
        XCTAssertEqual(WidgetSizeChoice.all.sizes, [.small, .medium, .large])
        XCTAssertEqual(WidgetSizeChoice.extraLarge.sizes, [.extraLarge])
        XCTAssertEqual(WidgetSizeChoice.available.contains(.extraLarge), WidgetSize.extraLarge.isAvailable)
        XCTAssertEqual(WidgetSizeChoice.all.initialSize, .medium)
        XCTAssertEqual(WidgetSizeChoice.all.title, "All three")
        XCTAssertEqual(WidgetSizeChoice.medium.title, "Medium")
        XCTAssertEqual(WidgetSizeChoice.small.sizes, [.small])
    }

    func testPreviewRequestsStayDistinctFromOrdinaryEdits() {
        XCTAssertEqual(SampleWidgetGeneration.requestedSizes("Make a small version too."), [.small])
        XCTAssertEqual(SampleWidgetGeneration.requestedSizes("Make an extra large version too."), [.extraLarge])
        XCTAssertEqual(SampleWidgetGeneration.requestedSizes("Add the missing size"), [.small, .medium, .large])
        XCTAssertEqual(SampleWidgetGeneration.requestedSizes("Add a full page version"), [.extraLarge])
        XCTAssertNil(SampleWidgetGeneration.requestedSizes("Make it blue"))
    }

    func testSizePhrasesMatchLiveGenerator() throws {
        let file = try XCTUnwrap(Bundle.module.url(forResource: "size-requests", withExtension: "json", subdirectory: "Fixtures"))
        let cases = try JSONDecoder().decode([[String]].self, from: Data(contentsOf: file))
        for row in cases {
            let sizes = SampleWidgetGeneration.requestedSizes(row[0]) ?? []
            XCTAssertEqual(sizes.map(\.rawValue).joined(separator: " "), row[1], row[0])
        }
    }

    func testAddSizesInDraftAndSavedChat() throws {
        let sample = try fixture("countdown")
        let generator = SampleGenerationService { $0 == .countdown ? sample : nil }
        var square = sample
        square.layouts = [.small: try XCTUnwrap(sample.layouts[.small])]
        square.name = "My trip"
        for original in [nil, Optional(square)] {
            var state = WidgetChatState(original: original, design: square)
            let turn = try XCTUnwrap(state.send("can you generate another one that's rectangle"))
            state.begin(turn)
            let result = try XCTUnwrap(generator.generate(
                prompt: turn.prompt, sizes: state.settledSizes, existing: state.design, now: .now, calendar: .current
            ))
            state.setPartialDesign(result.design)
            XCTAssertEqual(state.settledSizes, [.small])
            XCTAssertFalse(state.canSave)
            state.complete(turn.id, result: result)
            XCTAssertEqual(state.settledSizes, [.small, .medium])
            XCTAssertEqual(state.previewSize(initial: .small), .medium)
            state.selectPreviewSize(.large)
            XCTAssertEqual(state.previewSize(initial: .small), .medium)
            state.selectPreviewSize(.small)
            XCTAssertEqual(state.previewSize(initial: .medium), .small)
            XCTAssertTrue(state.canSave)
            var expected = square
            expected.layouts[.medium] = sample.layouts[.medium]
            XCTAssertEqual(state.design, expected)

            let saved = try JSONEncoder().encode(XCTUnwrap(state.design))
            var reopened = WidgetChatState(original: try JSONDecoder().decode(WidgetDesign.self, from: saved))
            XCTAssertEqual(reopened.settledSizes, [.small, .medium])
            XCTAssertEqual(reopened.design, expected)
            let all = try XCTUnwrap(reopened.send("add all missing Home Screen sizes"))
            reopened.begin(all)
            let expanded = try XCTUnwrap(generator.generate(
                prompt: all.prompt, sizes: reopened.settledSizes, existing: reopened.design, now: .now, calendar: .current
            ))
            reopened.setPartialDesign(expanded.design)
            reopened.fail("Connection lost")
            XCTAssertEqual(reopened.design, expected)
            XCTAssertEqual(reopened.settledSizes, [.small, .medium])
            let duplicate = try XCTUnwrap(state.send("add medium"))
            state.begin(duplicate)
            state.complete(duplicate.id, result: try XCTUnwrap(generator.generate(
                prompt: duplicate.prompt, sizes: state.settledSizes, existing: state.design, now: .now, calendar: .current
            )))
            XCTAssertTrue(state.undo("undo"))
            XCTAssertEqual(state.settledSizes, [.small], "A duplicate request must not consume an undo step.")
            XCTAssertTrue(state.design == square)
            XCTAssertEqual(state.previewSize(initial: .small), .small)
            XCTAssertEqual(expanded.design.layouts, sample.layouts)
        }
    }

    func testSampleKindMapping() {
        XCTAssertEqual(
            SampleWidgetGeneration.sampleKind(for: "A sunrise forecast for Mount Tam"),
            .mountTam
        )
        XCTAssertEqual(SampleWidgetGeneration.SampleKind.mountTam.rawValue, "mount-tam")
        XCTAssertEqual(SampleWidgetGeneration.sampleKind(for: "Tide at Bolinas"), .sunsetScene)
        XCTAssertEqual(SampleWidgetGeneration.sampleKind(for: "Something else entirely"), .note)
    }

    func testSendStreamCompleteLifecycle() throws {
        let fixture = try fixture("note")
        var state = WidgetChatState()
        let turn = try XCTUnwrap(state.send("  A note for today  "))
        XCTAssertEqual(turn.prompt, "A note for today")
        state.begin(turn)
        XCTAssertNil(state.send("second prompt while generating"))
        XCTAssertTrue(state.isGenerating)

        state.setStreamingReply("Here's a", to: turn.id)
        XCTAssertEqual(state.turns.last?.reply, "Here's a")
        XCTAssertTrue(state.completedTurns.isEmpty, "A streaming reply is not a completed turn.")
        XCTAssertFalse(state.canSave)

        state.complete(turn.id, result: .init(design: fixture, reply: "Here's a note."))
        XCTAssertFalse(state.isGenerating)
        XCTAssertEqual(state.completedTurns.map(\.id), [turn.id])
        XCTAssertEqual(state.completedTurns.last?.reply, "Here's a note.")
        XCTAssertTrue(state.hasChanges)
        XCTAssertTrue(state.canSave)
    }

    func testPartialDesignPreviewsWhileGenerating() throws {
        let fixture = try fixture("note")
        var state = WidgetChatState()
        let turn = try XCTUnwrap(state.send("A note"))
        state.begin(turn)
        state.setPartialDesign(fixture)
        XCTAssertEqual(state.design, fixture)
        XCTAssertTrue(state.isGenerating)
        XCTAssertFalse(state.canSave)

        state.fail("boom")
        state.setPartialDesign(fixture)
        XCTAssertNil(state.design, "A failed build must not leave a half-built design behind.")
    }

    func testStreamAndThrownErrorsCountOncePerBuildAttempt() throws {
        var state = WidgetChatState()
        let turn = try XCTUnwrap(state.send("A blue card"))
        state.begin(turn)
        state.note(.error("Offline"))
        XCTAssertTrue(state.failActiveBuild("Offline"))
        XCTAssertFalse(state.failActiveBuild("Duplicate error"))
        XCTAssertEqual(state.errorMessage, "Offline")
        let retry = try XCTUnwrap(state.retry())
        state.begin(retry)
        XCTAssertTrue(state.failActiveBuild("Retry failed"))
        XCTAssertEqual(state.errorMessage, "Retry failed")
    }

    func testFailRetryAndEditFailedPrompt() throws {
        var state = WidgetChatState()
        let turn = try XCTUnwrap(state.send("A countdown to the weekend"))
        state.begin(turn)
        state.fail(ChatCompletion.interruptedMessage)
        XCTAssertFalse(state.isGenerating)
        XCTAssertEqual(state.turns.count, 1, "The failed prompt stays in the transcript.")

        XCTAssertEqual(state.retry()?.id, turn.id)
        XCTAssertTrue(state.isGenerating)
        XCTAssertNil(state.errorMessage)

        state.fail(ChatCompletion.interruptedMessage)
        XCTAssertEqual(state.editFailedPrompt(), "A countdown to the weekend")
        XCTAssertTrue(state.turns.isEmpty)
        XCTAssertNil(state.errorMessage)
    }

    func testStopRemovesStreamingTurnAndRestoresPrompt() throws {
        var state = WidgetChatState()
        let turn = try XCTUnwrap(state.send("The moon tonight"))
        state.begin(turn)
        state.setStreamingReply("Here", to: turn.id)
        XCTAssertEqual(state.stop(), "The moon tonight")
        XCTAssertTrue(state.turns.isEmpty)
        XCTAssertFalse(state.isGenerating)
        XCTAssertNil(state.stop(), "Stopping an idle chat does nothing.")
    }

    func testUndoPutsThePreviousDesignBack() throws {
        let first = try fixture("note")
        var second = first
        second.name = "Green note"
        var state = WidgetChatState()
        XCTAssertFalse(state.undo("undo"), "Nothing to undo before the first build.")
        for (prompt, design) in [("a note", first), ("make it green", second)] {
            let turn = try XCTUnwrap(state.send(prompt))
            state.begin(turn)
            state.complete(turn.id, result: .init(design: design, reply: "Done."))
        }
        XCTAssertFalse(state.undo("Undo the green text and make it blue"), "That is an edit.")
        XCTAssertTrue(state.undo("Undo that."))
        XCTAssertEqual(state.design, first)
        XCTAssertEqual(state.completedTurns.count, 3)
        XCTAssertFalse(state.canUndo)
        XCTAssertEqual(state.changes, 1, "The first build is free of charge, and undo gives nothing back.")
    }

    func testOnlyFinishedChangesCount() throws {
        let first = try fixture("note")
        var state = WidgetChatState(design: first, changes: 2)
        let failed = try XCTUnwrap(state.send("make it green"))
        state.begin(failed)
        state.fail("Offline")
        XCTAssertEqual(state.changes, 2)
        let same = try XCTUnwrap(state.retry())
        state.begin(same)
        state.complete(same.id, result: .init(design: first, reply: "Nothing to change."))
        XCTAssertEqual(state.changes, 2)
        var second = first
        second.name = "Green note"
        let turn = try XCTUnwrap(state.send("make it green"))
        state.begin(turn)
        state.complete(turn.id, result: .init(design: second, reply: "Done."))
        XCTAssertEqual(state.changes, 3)
    }

    func testConnectorQuestionSurvivesRestoreAndResumesOnce() throws {
        var state = WidgetChatState()
        let first = try XCTUnwrap(state.send("My Todoist tasks"))
        state.begin(first)
        let question = ChatQuestion(text: "Connect Todoist?", options: ["Use sample data"], connectorID: "todoist")
        state.ask(first.id, question, photo: .init(name: "Photo", assetID: "photo"))
        let saved = try JSONEncoder().encode(state.snapshot)
        state = WidgetChatState(restoring: try JSONDecoder().decode(WidgetChatState.Snapshot.self, from: saved))
        XCTAssertEqual(state.question, question)
        XCTAssertEqual(state.questionPhoto?.assetID, "photo")
        var typed = state
        XCTAssertNil(typed.send("Todoist connected")?.isConnectionConfirmation)
        let next = try XCTUnwrap(state.send("Todoist connected", connectionConfirmed: true))
        XCTAssertEqual(next.isConnectionConfirmation, true)
        state.begin(next)
        XCTAssertNil(state.send("Todoist connected"))
        var stopped = state
        XCTAssertEqual(stopped.stop(), "")
        XCTAssertEqual(stopped.question, question)
        XCTAssertFalse(stopped.isGenerating)
        XCTAssertEqual(stopped.turns.last?.id, first.id)
        XCTAssertEqual(state.lastRequest?.prompt, first.prompt)
        XCTAssertEqual(state.lastRequest?.answers, [.init(question: question.text, answer: next.prompt)])
    }

    func testSampleChoiceSurvivesRetryWithoutTreatingTypedTextAsConsent() throws {
        var state = WidgetChatState()
        let first = try XCTUnwrap(state.send("My Todoist tasks"))
        state.begin(first)
        state.ask(first.id, ChatQuestion(text: "Connect Todoist?", options: [], connectorID: "todoist"))
        var typed = state
        let plain = try XCTUnwrap(typed.send("Use sample data"))
        typed.begin(plain)
        XCTAssertNil(typed.lastRequest?.answers.last?.sampleConnectorID)
        let sample = try XCTUnwrap(state.send("Use sample data", sampleConnectorID: "todoist"))
        state.begin(sample)
        state.fail("offline")
        let saved = try JSONEncoder().encode(state.snapshot)
        state = WidgetChatState(restoring: try JSONDecoder().decode(WidgetChatState.Snapshot.self, from: saved))
        let retry = try XCTUnwrap(state.retry())
        state.begin(retry)
        let request = try XCTUnwrap(state.lastRequest)
        let url = try XCTUnwrap(URL(string: "https://example.com"))
        let bridge = LocalBridgeGenerationService(baseURL: url, token: "t") { _, _, _ in [] }
        let data = try bridge.encodeBody(mode: "create", chat: request, sizes: [.small], existing: nil)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual((json["answers"] as? [[String: String]])?.last?["sampleConnectorId"], "todoist")
        XCTAssertTrue((json["supports"] as? [String])?.contains("connectorCards") == true)
        XCTAssertEqual(json["prompt"] as? String, first.prompt)
    }

    func testAnswerGoesOutWithTheFirstSentence() throws {
        var state = WidgetChatState()
        let first = try XCTUnwrap(state.send("My team's next game"))
        state.begin(first)
        state.ask(first.id, ChatQuestion(text: "Which team?", options: ["Lakers", "Ginebra"]))
        XCTAssertFalse(state.isGenerating)
        XCTAssertEqual(state.turns.last?.reply, "Which team?")
        XCTAssertTrue(state.progress.steps.isEmpty)

        let second = try XCTUnwrap(state.send("Lakers"))
        state.begin(second)
        let expected = [ChatAnswer(question: "Which team?", answer: "Lakers")]
        XCTAssertEqual(state.lastRequest?.prompt, "My team's next game")
        XCTAssertEqual(state.lastRequest?.answers, expected)
        XCTAssertEqual(state.lastRequest?.sentence, "My team's next game, Lakers")

        state.fail("boom")
        _ = state.retry()
        XCTAssertEqual(state.lastRequest?.answers, expected, "A retry must not lose the answer.")

        state.complete(second.id, result: .init(design: try fixture("note"), reply: "Done."))
        XCTAssertNil(state.question)
        let third = try XCTUnwrap(state.send("Make it red"))
        state.begin(third)
        XCTAssertEqual(state.lastRequest, ChatRequest(
            prompt: "Make it red", answers: [], earlier: ["My team's next game", "Lakers"]
        ))
    }

    func testAnEditKnowsWhatEarlierVersionsRead() throws {
        var state = WidgetChatState()
        let first = try XCTUnwrap(state.send("Weather in Tokyo"))
        state.begin(first)
        var design = try fixture("note")
        design.bindings = Bindings(web: WebBinding(url: "https://a.test/x", mappings: ["t": "t"], refreshMinutes: 30))
        state.complete(first.id, result: .init(design: design, reply: "Done."))
        state.begin(try XCTUnwrap(state.send("Another source")))
        XCTAssertEqual(state.lastRequest?.earlier, ["Weather in Tokyo (this read https://a.test/x)"])
    }

    func testStoppingAnAnswerKeepsTheQuestion() throws {
        var state = WidgetChatState()
        let first = try XCTUnwrap(state.send("My flight"))
        state.begin(first)
        state.ask(first.id, ChatQuestion(text: "Which flight?", options: []))
        let second = try XCTUnwrap(state.send("PR 100"))
        state.begin(second)
        XCTAssertEqual(state.stop(), "PR 100")
        XCTAssertEqual(state.question?.text, "Which flight?")
        let again = try XCTUnwrap(state.send("PR 101"))
        state.begin(again)
        XCTAssertEqual(state.lastRequest?.sentence, "My flight, PR 101")
    }

    func testLeavingMidBuildIsUnfinished() throws {
        var state = WidgetChatState()
        XCTAssertFalse(state.isUnfinished)
        let turn = try XCTUnwrap(state.send("Bitcoin price"))
        state.begin(turn)
        XCTAssertTrue(state.isUnfinished)
        state.fail("Lost the connection")
        XCTAssertTrue(state.isUnfinished)
        _ = state.retry()
        state.ask(turn.id, ChatQuestion(text: "Which currency?", options: []))
        XCTAssertTrue(state.isUnfinished)

        var stopped = WidgetChatState()
        stopped.begin(try XCTUnwrap(stopped.send("Bitcoin price")))
        _ = stopped.stop()
        XCTAssertFalse(stopped.isUnfinished)
    }

    func testEditStateStartsUnchanged() throws {
        let fixture = try fixture("note")
        var state = WidgetChatState(original: fixture)
        XCTAssertFalse(state.hasChanges)
        XCTAssertFalse(state.canSave)
        let turn = try XCTUnwrap(state.send("Call it Weekend plans."))
        state.begin(turn)
        state.complete(turn.id, result: SampleWidgetGeneration.refine(fixture, prompt: turn.prompt))
        XCTAssertTrue(state.hasChanges)
        XCTAssertTrue(state.canSave)
    }

    func testCountdownFallbackUsesCalendarDays() throws {
        let seed = try fixture("countdown")
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let design = try XCTUnwrap(SampleWidgetGeneration.build(
            prompt: "a countdown for my trip", sample: seed,
            sizes: [.large], now: now, calendar: calendar
        )?.design)
        let timestamp = try XCTUnwrap(design.bindings?.countdown?.target)
        XCTAssertEqual(
            ISO8601DateFormatter().date(from: timestamp),
            calendar.date(byAdding: .day, value: 7, to: now)
        )
    }

    func testRepliesUseStraightApostrophes() throws {
        let seed = try fixture("note")
        let result = try XCTUnwrap(SampleWidgetGeneration.build(
            prompt: "A sunrise forecast for Mount Tam", sample: seed,
            sizes: [.large], now: .now, calendar: .current
        ))
        XCTAssertTrue(result.reply.contains("'"))
        XCTAssertFalse(result.reply.contains("\u{2019}"))
    }

    private func fixture(_ name: String) throws -> WidgetDesign {
        let url = try XCTUnwrap(Bundle.module.url(
            forResource: name, withExtension: "json", subdirectory: "Fixtures/examples"
        ))
        return try JSONDecoder().decode(WidgetDesign.self, from: Data(contentsOf: url))
    }
}
