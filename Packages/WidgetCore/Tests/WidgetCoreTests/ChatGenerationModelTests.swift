import Foundation
import XCTest
@testable import WidgetCore

// Seeded model-based transition tests for WidgetChatState.
//
// ModelState is a line-by-line mirror of the transitions in
// ChatGeneration.swift. Each random step applies the same operation to the
// real state and to the model, then compares every observable field and
// checks the global invariants. The seed and step index are in every
// failure message, so a failure replays deterministically.

private struct SeededRNG {
    var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    // SplitMix64. Deterministic across runs and platforms.
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func nextInt(_ upperBound: Int) -> Int {
        precondition(upperBound > 0)
        return Int(next() % UInt64(upperBound))
    }

    mutating func pick<T>(_ values: [T]) -> T {
        values[nextInt(values.count)]
    }
}

private struct ModelTurn {
    let id: UUID
    let prompt: String
    var reply: String?
}

private struct ModelState {
    var turns: [ModelTurn] = []
    var design: WidgetDesign?
    var isGenerating = false
    var errorMessage: String?
    var inFlightTurnID: UUID?
    let original: WidgetDesign?

    init(original: WidgetDesign? = nil) {
        self.original = original
        self.design = original
    }

    var hasChanges: Bool { design != nil && design != original }
    var canSave: Bool { hasChanges && !isGenerating && errorMessage == nil }
    var completedIDs: [UUID] {
        turns.filter { $0.reply != nil && $0.id != inFlightTurnID }.map(\.id)
    }

    // The real state mints the turn id. The model borrows it so ids line up.
    @discardableResult
    mutating func send(_ prompt: String, assignedID: UUID?) -> Bool {
        let sentence = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isGenerating, !sentence.isEmpty else { return false }
        if errorMessage != nil { _ = removeUnfinishedTurn() }
        turns.append(ModelTurn(
            id: assignedID ?? UUID(),
            prompt: String(sentence.prefix(500)),
            reply: nil
        ))
        return true
    }

    mutating func begin(_ turnID: UUID) {
        guard turns.last?.id == turnID else { return }
        inFlightTurnID = turnID
        isGenerating = true
        errorMessage = nil
    }

    @discardableResult
    mutating func retry() -> ModelTurn? {
        guard errorMessage != nil,
              let turn = turns.last, turn.id == inFlightTurnID else { return nil }
        errorMessage = nil
        isGenerating = true
        return turn
    }

    @discardableResult
    mutating func editFailedPrompt() -> String? {
        guard errorMessage != nil else { return nil }
        let prompt = removeUnfinishedTurn()
        errorMessage = nil
        return prompt
    }

    @discardableResult
    mutating func stop() -> String? {
        guard isGenerating else { return nil }
        isGenerating = false
        return removeUnfinishedTurn()
    }

    mutating func setStreamingReply(_ reply: String, to turnID: UUID) {
        guard let index = turns.firstIndex(where: { $0.id == turnID }) else { return }
        turns[index].reply = reply
    }

    mutating func complete(_ turnID: UUID, result: SampleWidgetGeneration.Result) {
        // Matches production: `fail` keeps `inFlightTurnID` set, so a
        // completion after a failure still lands; once cleared (idle,
        // completed, stopped, removed) a late callback is a no-op.
        guard turns.last?.id == turnID, inFlightTurnID == turnID else { return }
        design = result.design
        turns[turns.count - 1].reply = result.reply
        isGenerating = false
        inFlightTurnID = nil
        errorMessage = nil
    }

    mutating func fail(_ message: String) {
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

private enum OpOutcome {
    case send(sent: WidgetChatTurn?, prompt: String)
    case begin
    case streaming
    case complete(targetID: UUID, reply: String)
    case fail(message: String)
    case retry(WidgetChatTurn?)
    case edit(String?)
    case stop(String?)
}

final class ChatGenerationModelTests: XCTestCase {
    // MARK: - Random model sequences

    func testModelSequencesSeed42() throws {
        try runModel(seed: 42, stepCount: 300, original: nil)
    }

    func testModelSequencesSeed20261212() throws {
        try runModel(seed: 20_261_212, stepCount: 300, original: nil)
    }

    func testModelSequencesSeed7FromEditState() throws {
        try runModel(seed: 7, stepCount: 300, original: try fixture("note"))
    }

    func testModelSequencesSeed987654321FromEditState() throws {
        try runModel(seed: 987_654_321, stepCount: 300, original: try fixture("countdown"))
    }

    private func runModel(seed: UInt64, stepCount: Int, original: WidgetDesign?) throws {
        let noteFixture = try fixture("note")
        let countdownFixture = try fixture("countdown")
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)
        let countdownResult = try XCTUnwrap(SampleWidgetGeneration.build(
            prompt: "a countdown for my trip", sample: countdownFixture,
            sizes: [.large], now: fixedNow, calendar: calendar
        ))
        let noteResult = SampleWidgetGeneration.Result(design: noteFixture, reply: "Here's a note.")

        var rng = SeededRNG(seed: seed)
        var state = WidgetChatState(original: original)
        var model = ModelState(original: original)
        var knownTurns: [WidgetChatTurn] = []
        var history: [String] = []

        let prompts = [
            "",
            "   ",
            "A note for today",
            "  padded prompt  ",
            "The moon tonight",
            "a countdown for my trip",
            "Call it Weekend plans.",
            String(repeating: "x", count: 600),
            "\n\twhitespace wrapped\n",
        ]
        let replies = ["", "H", "Here", "Here's a", "Here's a note.", "streaming partial reply"]
        let failMessages = [
            ChatCompletion.interruptedMessage,
            ChatCompletion.missingSampleMessage,
            "boom",
        ]

        for step in 0..<stepCount {
            let preGenerating = state.isGenerating
            let preError = state.errorMessage
            let preLastID = state.turns.last?.id
            let preLastPrompt = state.turns.last?.prompt
            let preCount = state.turns.count
            let preInFlight = state.inFlightTurnID

            var opDescription = ""
            var outcome: OpOutcome = .begin
            let roll = rng.nextInt(100)
            if roll < 18 {
                let prompt = rng.pick(prompts)
                let sent = state.send(prompt)
                let appended = model.send(prompt, assignedID: sent?.id)
                XCTAssertEqual(
                    sent != nil, appended,
                    "seed=\(seed) step=\(step) send validity diverged from the model"
                )
                if let sent { knownTurns.append(sent) }
                opDescription = "send(chars=\(prompt.count))->\(sent != nil)"
                outcome = .send(sent: sent, prompt: prompt)
            } else if roll < 30 {
                let target = pickTurn(rng: &rng, state: state, knownTurns: knownTurns)
                state.begin(target)
                model.begin(target.id)
                opDescription = "begin(\(target.id))"
                outcome = .begin
            } else if roll < 45 {
                let targetID = pickTurn(rng: &rng, state: state, knownTurns: knownTurns).id
                let reply = rng.pick(replies)
                state.setStreamingReply(reply, to: targetID)
                model.setStreamingReply(reply, to: targetID)
                opDescription = "setStreamingReply(\(targetID))"
                outcome = .streaming
            } else if roll < 60 {
                let targetID = pickTurn(rng: &rng, state: state, knownTurns: knownTurns).id
                let result = rng.nextInt(2) == 0 ? noteResult : countdownResult
                state.complete(targetID, result: result)
                model.complete(targetID, result: result)
                opDescription = "complete(\(targetID))"
                outcome = .complete(targetID: targetID, reply: result.reply)
            } else if roll < 70 {
                let message = rng.pick(failMessages)
                state.fail(message)
                model.fail(message)
                opDescription = "fail"
                outcome = .fail(message: message)
            } else if roll < 80 {
                let retried = state.retry()
                let modelRetried = model.retry()
                XCTAssertEqual(
                    retried?.id, modelRetried?.id,
                    "seed=\(seed) step=\(step) retry return diverged from the model"
                )
                opDescription = "retry->\(retried != nil)"
                outcome = .retry(retried)
            } else if roll < 90 {
                let edited = state.editFailedPrompt()
                let modelEdited = model.editFailedPrompt()
                XCTAssertEqual(
                    edited, modelEdited,
                    "seed=\(seed) step=\(step) editFailedPrompt return diverged from the model"
                )
                opDescription = "editFailedPrompt"
                outcome = .edit(edited)
            } else {
                let stopped = state.stop()
                let modelStopped = model.stop()
                XCTAssertEqual(
                    stopped, modelStopped,
                    "seed=\(seed) step=\(step) stop return diverged from the model"
                )
                opDescription = "stop"
                outcome = .stop(stopped)
            }

            let context =
                "seed=\(seed) step=\(step) op=\(opDescription) "
                + "history=\(history.suffix(12).joined(separator: " > "))"
            history.append(opDescription)

            checkOutcome(
                outcome,
                preGenerating: preGenerating, preError: preError,
                preLastID: preLastID, preLastPrompt: preLastPrompt,
                preCount: preCount, preInFlight: preInFlight,
                state: state, context: context
            )
            assertMatchesModel(state: state, model: model, context: context)
        }
    }

    // Mostly the last turn so begin and complete usually land, sometimes a
    // stale known turn or a ghost turn that was never sent.
    private func pickTurn(
        rng: inout SeededRNG, state: WidgetChatState, knownTurns: [WidgetChatTurn]
    ) -> WidgetChatTurn {
        let roll = rng.nextInt(10)
        if roll < 6, let last = state.turns.last { return last }
        if roll < 9, !knownTurns.isEmpty { return knownTurns[rng.nextInt(knownTurns.count)] }
        return WidgetChatTurn(id: UUID(), prompt: "ghost")
    }

    private func checkOutcome(
        _ outcome: OpOutcome,
        preGenerating: Bool, preError: String?,
        preLastID: UUID?, preLastPrompt: String?,
        preCount: Int, preInFlight: UUID?,
        state: WidgetChatState, context: String
    ) {
        switch outcome {
        case let .send(sent, prompt):
            let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
            if preGenerating || trimmed.isEmpty {
                XCTAssertNil(sent, "send must be rejected while generating or empty. \(context)")
            } else {
                XCTAssertEqual(
                    sent?.prompt, String(trimmed.prefix(500)),
                    "send stores the trimmed, 500 character capped prompt. \(context)"
                )
                XCTAssertEqual(
                    sent?.id, state.turns.last?.id,
                    "send appends the new turn last. \(context)"
                )
            }
        case .begin, .streaming:
            break
        case let .complete(targetID, reply):
            if targetID == preLastID, targetID == preInFlight {
                XCTAssertEqual(
                    state.turns.last?.reply, reply,
                    "complete writes the reply to the last in-flight turn. \(context)"
                )
                XCTAssertFalse(state.isGenerating, context)
                XCTAssertNil(state.inFlightTurnID, context)
                XCTAssertNil(state.errorMessage, context)
            } else {
                // Not the in-flight last turn (idle, already completed,
                // stale, or ghost): complete changes nothing.
                XCTAssertEqual(state.errorMessage, preError, context)
                XCTAssertEqual(state.inFlightTurnID, preInFlight, context)
                XCTAssertEqual(state.isGenerating, preGenerating, context)
            }
        case let .fail(message):
            XCTAssertEqual(state.errorMessage, message, "fail records the error. \(context)")
            XCTAssertFalse(state.isGenerating, "fail stops generation. \(context)")
        case let .retry(retried):
            let valid = preError != nil && preLastID != nil && preLastID == preInFlight
            if valid {
                XCTAssertEqual(
                    retried?.id, preLastID,
                    "retry returns the failed in-flight turn. \(context)"
                )
                XCTAssertTrue(state.isGenerating, "retry resumes generation. \(context)")
                XCTAssertNil(state.errorMessage, "retry clears the error. \(context)")
            } else {
                XCTAssertNil(
                    retried,
                    "retry is only valid from the failed, in-flight state. \(context)"
                )
                XCTAssertEqual(
                    state.errorMessage, preError,
                    "a rejected retry changes nothing. \(context)"
                )
                XCTAssertEqual(
                    state.isGenerating, preGenerating,
                    "a rejected retry changes nothing. \(context)"
                )
            }
        case let .edit(edited):
            if preError == nil {
                XCTAssertNil(edited, "editFailedPrompt needs an error. \(context)")
            } else {
                let expected: String? =
                    (preLastID != nil && preLastID == preInFlight) ? preLastPrompt : nil
                XCTAssertEqual(
                    edited, expected,
                    "editFailedPrompt restores the exact stored prompt. \(context)"
                )
                XCTAssertNil(state.errorMessage, "editFailedPrompt clears the error. \(context)")
                if edited != nil, let preLastID {
                    XCTAssertFalse(
                        state.turns.contains { $0.id == preLastID },
                        "editFailedPrompt removes the failed turn. \(context)"
                    )
                }
            }
        case let .stop(stopped):
            if !preGenerating {
                XCTAssertNil(stopped, "stop is a no-op when idle. \(context)")
            } else {
                let expected: String? =
                    (preLastID != nil && preLastID == preInFlight) ? preLastPrompt : nil
                XCTAssertEqual(
                    stopped, expected,
                    "stop restores the exact stored prompt. \(context)"
                )
                if stopped != nil {
                    XCTAssertEqual(
                        state.turns.count, preCount - 1,
                        "stop removes the streaming turn. \(context)"
                    )
                    if let preLastID {
                        XCTAssertFalse(
                            state.turns.contains { $0.id == preLastID },
                            "stop removes the streaming turn. \(context)"
                        )
                    }
                }
            }
            XCTAssertFalse(state.isGenerating, "stop ends generation. \(context)")
        }
    }

    private func assertMatchesModel(state: WidgetChatState, model: ModelState, context: String) {
        XCTAssertEqual(state.turns.count, model.turns.count, context)
        for (actual, expected) in zip(state.turns, model.turns) {
            XCTAssertEqual(actual.id, expected.id, context)
            XCTAssertEqual(actual.prompt, expected.prompt, context)
            XCTAssertEqual(actual.reply, expected.reply, context)
        }
        XCTAssertEqual(state.isGenerating, model.isGenerating, context)
        XCTAssertEqual(state.errorMessage, model.errorMessage, context)
        XCTAssertEqual(state.inFlightTurnID, model.inFlightTurnID, context)
        XCTAssertEqual(state.design, model.design, context)
        XCTAssertEqual(state.hasChanges, model.hasChanges, context)
        XCTAssertEqual(state.canSave, model.canSave, context)
        XCTAssertEqual(state.completedTurns.map(\.id), model.completedIDs, context)

        let ids = state.turns.map(\.id)
        XCTAssertEqual(
            Set(ids).count, ids.count,
            "duplicate turn ids. \(context)"
        )
        if let inFlight = state.inFlightTurnID {
            XCTAssertEqual(
                ids.filter { $0 == inFlight }.count, 1,
                "the in-flight turn must exist exactly once. \(context)"
            )
        }
        XCTAssertFalse(
            state.isGenerating && state.errorMessage != nil,
            "generating with an error set. \(context)"
        )
        if state.isGenerating {
            XCTAssertEqual(
                state.inFlightTurnID, state.turns.last?.id,
                "while generating, the in-flight turn is the last turn. \(context)"
            )
        }
    }

    // MARK: - Targeted transitions

    func testStopAfterRetryRemovesStreamingTurnAndRestoresPrompt() throws {
        var state = WidgetChatState()
        let turn = try XCTUnwrap(state.send("The moon tonight"))
        state.begin(turn)
        state.setStreamingReply("Here", to: turn.id)
        state.fail(ChatCompletion.interruptedMessage)
        XCTAssertEqual(state.retry()?.id, turn.id)
        state.setStreamingReply("Here's the moon", to: turn.id)
        XCTAssertEqual(state.stop(), "The moon tonight")
        XCTAssertTrue(state.turns.isEmpty)
        XCTAssertFalse(state.isGenerating)
        XCTAssertNil(state.inFlightTurnID)
        XCTAssertNil(state.stop(), "Stopping an idle chat does nothing.")
    }

    func testRetryOnlyValidFromFailedState() throws {
        let design = try fixture("note")
        var state = WidgetChatState()
        XCTAssertNil(state.retry(), "Idle chat has nothing to retry.")
        let turn = try XCTUnwrap(state.send("A note for today"))
        XCTAssertNil(state.retry(), "A turn that never began cannot retry.")
        state.begin(turn)
        XCTAssertNil(state.retry(), "A generating turn cannot retry.")
        state.fail(ChatCompletion.interruptedMessage)
        XCTAssertEqual(state.retry()?.id, turn.id)
        XCTAssertTrue(state.isGenerating)
        XCTAssertNil(state.errorMessage)
        state.fail(ChatCompletion.interruptedMessage)
        XCTAssertEqual(state.editFailedPrompt(), "A note for today")
        XCTAssertNil(state.retry(), "After editing, the failed state is gone.")
        let second = try XCTUnwrap(state.send("The moon tonight"))
        state.begin(second)
        state.complete(second.id, result: .init(design: design, reply: "Here's a note."))
        XCTAssertNil(state.retry(), "A completed chat has nothing to retry.")
    }

    func testEditFailedPromptRestoresExactStoredPrompt() throws {
        var state = WidgetChatState()
        let turn = try XCTUnwrap(state.send("  \(String(repeating: "x", count: 600))  "))
        XCTAssertEqual(turn.prompt.count, 500, "send caps the stored prompt at 500 characters.")
        state.begin(turn)
        state.setStreamingReply("partial", to: turn.id)
        state.fail(ChatCompletion.missingSampleMessage)
        XCTAssertEqual(state.editFailedPrompt(), String(repeating: "x", count: 500))
        XCTAssertTrue(state.turns.isEmpty)
        XCTAssertNil(state.errorMessage)

        let second = try XCTUnwrap(state.send("  A countdown to the weekend  \n"))
        state.begin(second)
        state.fail(ChatCompletion.interruptedMessage)
        XCTAssertEqual(state.editFailedPrompt(), "A countdown to the weekend")
        XCTAssertTrue(state.turns.isEmpty)
    }

    func testSendAfterFailureRemovesFailedTurnAndKeepsCompletedTurns() throws {
        let design = try fixture("note")
        var state = WidgetChatState()
        let first = try XCTUnwrap(state.send("First prompt"))
        state.begin(first)
        state.complete(first.id, result: .init(design: design, reply: "First reply."))
        let failed = try XCTUnwrap(state.send("Second prompt"))
        state.begin(failed)
        state.fail(ChatCompletion.interruptedMessage)

        let third = try XCTUnwrap(state.send("Third prompt"))
        XCTAssertEqual(
            state.turns.map(\.id), [first.id, third.id],
            "Sending after a failure replaces only the failed turn."
        )
        XCTAssertEqual(
            state.errorMessage, ChatCompletion.interruptedMessage,
            "The error stays until the new turn begins."
        )
        state.begin(third)
        XCTAssertNil(state.errorMessage)
        XCTAssertTrue(state.isGenerating)
    }

    func testFailAfterCompleteKeepsCompletedTurnAndBlocksRetry() throws {
        let design = try fixture("note")
        var state = WidgetChatState()
        let turn = try XCTUnwrap(state.send("A note for today"))
        state.begin(turn)
        state.complete(turn.id, result: .init(design: design, reply: "Here's a note."))

        state.fail(ChatCompletion.interruptedMessage)
        XCTAssertEqual(state.turns.count, 1)
        XCTAssertEqual(state.turns.first?.reply, "Here's a note.")
        XCTAssertNil(state.retry(), "No in-flight turn, so retry cannot revive a completed turn.")
        XCTAssertNil(state.editFailedPrompt(), "Nothing unfinished to restore.")
        XCTAssertNil(state.errorMessage, "editFailedPrompt still clears the error.")
        XCTAssertEqual(state.turns.first?.id, turn.id)
        XCTAssertEqual(state.turns.first?.reply, "Here's a note.")
    }

    func testStopIsNoOpWhenIdleOrFailed() throws {
        var state = WidgetChatState()
        XCTAssertNil(state.stop())
        let turn = try XCTUnwrap(state.send("The moon tonight"))
        XCTAssertNil(state.stop(), "Not generating yet.")
        XCTAssertEqual(state.turns.count, 1)
        state.begin(turn)
        state.fail(ChatCompletion.interruptedMessage)
        XCTAssertNil(state.stop(), "The failed state is not generating.")
        XCTAssertEqual(state.turns.count, 1, "The failed prompt stays for retry or edit.")
        XCTAssertEqual(state.errorMessage, ChatCompletion.interruptedMessage)
    }

    func testBeginStaleTurnIsNoOp() throws {
        let design = try fixture("note")
        var state = WidgetChatState()
        let first = try XCTUnwrap(state.send("First prompt"))
        state.begin(first)
        state.complete(first.id, result: .init(design: design, reply: "First reply."))
        let second = try XCTUnwrap(state.send("Second prompt"))

        state.begin(first)
        XCTAssertFalse(state.isGenerating, "Only the last turn can begin.")
        XCTAssertNil(state.inFlightTurnID)

        state.begin(second)
        XCTAssertTrue(state.isGenerating)
        state.begin(WidgetChatTurn(id: UUID(), prompt: "ghost"))
        XCTAssertTrue(state.isGenerating, "A ghost turn cannot steal the in-flight slot.")
        XCTAssertEqual(state.inFlightTurnID, second.id)
    }

    func testUnfinishedTurnNeverDuplicatedAcrossFailRetryCycles() throws {
        let design = try fixture("note")
        var state = WidgetChatState()
        let turn = try XCTUnwrap(state.send("A countdown to the weekend"))
        state.begin(turn)
        for _ in 0..<25 {
            XCTAssertNil(state.send("another prompt"), "Send is blocked while generating.")
            state.setStreamingReply("partial", to: turn.id)
            state.fail(ChatCompletion.interruptedMessage)
            XCTAssertEqual(state.retry()?.id, turn.id)
            XCTAssertEqual(state.turns.count, 1)
            XCTAssertEqual(
                state.turns.filter { $0.id == state.inFlightTurnID }.count, 1,
                "Exactly one unfinished turn at any time."
            )
            XCTAssertEqual(Set(state.turns.map(\.id)).count, state.turns.count)
        }
        state.complete(turn.id, result: .init(design: design, reply: "Here's a countdown."))
        XCTAssertEqual(state.turns.count, 1)
        XCTAssertEqual(state.completedTurns.map(\.id), [turn.id])
    }

    func testCompleteWhileIdleIsNoOpAndCompleteAfterFailStillLands() throws {
        let noteDesign = try fixture("note")
        let countdownDesign = try fixture("countdown")
        var state = WidgetChatState()
        let turn = try XCTUnwrap(state.send("A note for today"))
        state.begin(turn)
        state.complete(turn.id, result: .init(design: noteDesign, reply: "Here's a note."))
        XCTAssertEqual(state.design, noteDesign)

        // Idle now: the first completion cleared `inFlightTurnID`, so a
        // duplicate or late callback must not overwrite the reply and
        // design or clear a later error.
        state.complete(turn.id, result: .init(design: countdownDesign, reply: "Here's a countdown."))
        XCTAssertEqual(state.design, noteDesign)
        XCTAssertEqual(state.turns.first?.reply, "Here's a note.")
        state.fail(ChatCompletion.interruptedMessage)
        state.complete(turn.id, result: .init(design: countdownDesign, reply: "Here's a countdown."))
        XCTAssertEqual(state.errorMessage, ChatCompletion.interruptedMessage)
        XCTAssertEqual(state.design, noteDesign)
        XCTAssertEqual(state.turns.first?.reply, "Here's a note.")

        // A stale id never touches a newer last turn.
        let second = try XCTUnwrap(state.send("Second prompt"))
        state.complete(turn.id, result: .init(design: countdownDesign, reply: "Stale."))
        XCTAssertEqual(state.turns.last?.id, second.id)
        XCTAssertNil(state.turns.last?.reply)
        state.complete(UUID(), result: .init(design: countdownDesign, reply: "Ghost."))
        XCTAssertNil(state.turns.last?.reply)

        // `fail` leaves `inFlightTurnID` set, so a success that lands
        // after a failure still completes the same turn.
        state.begin(second)
        state.fail(ChatCompletion.interruptedMessage)
        state.complete(second.id, result: .init(design: countdownDesign, reply: "Here's a countdown."))
        XCTAssertEqual(state.design, countdownDesign)
        XCTAssertEqual(state.turns.last?.reply, "Here's a countdown.")
        XCTAssertNil(state.errorMessage)
        XCTAssertNil(state.inFlightTurnID)
    }

    // MARK: - Countdown fallback

    func testCountdownFallbackUsesCalendarDaysAcrossCalendars() throws {
        let seed = try fixture("countdown")
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var gregorianGMT = Calendar(identifier: .gregorian)
        gregorianGMT.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        var gregorianPlus14 = Calendar(identifier: .gregorian)
        gregorianPlus14.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 14 * 3600))
        var isoGMT = Calendar(identifier: .iso8601)
        isoGMT.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))

        for calendar in [gregorianGMT, gregorianPlus14, isoGMT] {
            let expected = try XCTUnwrap(calendar.date(byAdding: .day, value: 7, to: now))
            let design = try XCTUnwrap(SampleWidgetGeneration.build(
                prompt: "a countdown for my trip", sample: seed,
                sizes: [.large], now: now, calendar: calendar
            )?.design)
            let timestamp = try XCTUnwrap(design.bindings?.countdown?.target)
            XCTAssertEqual(
                ISO8601DateFormatter().date(from: timestamp), expected,
                "Non-weekend countdown fallback adds 7 calendar days (calendar: \(calendar.identifier))."
            )
        }
    }

    func testCountdownFallbackFollowsCalendarAcrossDSTTransition() throws {
        let seed = try fixture("countdown")
        let zoneIDs = ["America/New_York", "Europe/London", "Australia/Sydney", "Pacific/Auckland"]
        var foundCrossing = false
        for zoneID in zoneIDs {
            // VERIFY: named zone identifiers resolve on the test runner timezone database.
            let timeZone = try XCTUnwrap(TimeZone(identifier: zoneID))
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = timeZone
            // VERIFY: 1_767_225_600 is 2026-01-01 00:00 UTC. The scan covers the
            // whole year either way, so an offset here only shifts the window.
            for day in stride(from: 0, through: 370, by: 1) {
                let now = Date(timeIntervalSince1970: 1_767_225_600 + TimeInterval(day * 86_400))
                guard let calendarWeek = calendar.date(byAdding: .day, value: 7, to: now) else { continue }
                guard abs(calendarWeek.timeIntervalSince(now) - 604_800) > 0.5 else { continue }
                foundCrossing = true
                let design = try XCTUnwrap(SampleWidgetGeneration.build(
                    prompt: "a countdown for my trip", sample: seed,
                    sizes: [.large], now: now, calendar: calendar
                )?.design)
                let timestamp = try XCTUnwrap(design.bindings?.countdown?.target)
                let parsed = try XCTUnwrap(ISO8601DateFormatter().date(from: timestamp))
                XCTAssertEqual(
                    parsed, calendarWeek,
                    "Countdown fallback uses calendar days across DST (zone: \(zoneID))."
                )
                XCTAssertNotEqual(
                    parsed, now.addingTimeInterval(604_800),
                    "Countdown fallback must not be a fixed 7 day interval across DST (zone: \(zoneID))."
                )
                break
            }
        }
        XCTAssertTrue(
            foundCrossing,
            "Expected at least one DST-crossing week in the scanned zones. "
                + "// VERIFY: timezone database present on the test runner."
        )
    }

    private func fixture(_ name: String) throws -> WidgetDesign {
        let url = try XCTUnwrap(Bundle.module.url(
            forResource: name, withExtension: "json", subdirectory: "Fixtures/examples"
        ))
        return try JSONDecoder().decode(WidgetDesign.self, from: Data(contentsOf: url))
    }
}
