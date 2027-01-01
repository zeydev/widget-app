import Foundation
import XCTest
@testable import WidgetCore

final class ChatDraftTests: XCTestCase {
    /// What a force quit does: write, forget everything, read back.
    private func relaunch(_ state: WidgetChatState) throws -> WidgetChatState {
        WidgetChatState(restoring: try reread(draft(state)).chat)
    }

    private func reread(_ draft: ChatDraft) throws -> ChatDraft {
        try JSONDecoder().decode(ChatDraft.self, from: JSONEncoder().encode(draft))
    }

    private func draft(_ state: WidgetChatState, prompt: String = "") -> ChatDraft {
        ChatDraft(
            id: "5f0c7a52-8a55-4f0f-9f0e-0a4d6f4b1a11", widgetID: nil,
            updatedAt: Date(timeIntervalSince1970: 1_800_000_000),
            size: .medium, sizes: WidgetSize.standard, prompt: prompt, chat: state.snapshot
        )
    }

    private func built(_ prompt: String = "a quiet note") throws -> WidgetChatState {
        var state = WidgetChatState()
        let turn = try XCTUnwrap(state.send(prompt))
        state.begin(turn)
        state.complete(turn.id, result: .init(design: try fixture("note"), reply: "Ready."))
        return state
    }

    func testDraftReadsBackExactly() throws {
        var full = draft(try built(), prompt: "make it")
        full.widgetID = "widget"
        full.savedTurns = 2
        full.attachment = .init(name: "Photo", assetID: "waiting")
        full.turnPhoto = .init(name: "Photo", assetID: "sent")
        full.pictures = ["turn": "sent"]
        full.reservation = .init(id: UUID(), createdAt: Date(timeIntervalSince1970: 1_800_000_000))
        XCTAssertEqual(try reread(full), full)
    }

    func testFinishedChatContinuesWithUndoAndSize() throws {
        var state = try built()
        let first = try XCTUnwrap(state.design)
        state.selectPreviewSize(.small)
        var second = first
        second.name = "Second"
        let turn = try XCTUnwrap(state.send("rename it"))
        state.begin(turn)
        state.complete(turn.id, result: .init(design: second, reply: "Done."))

        var restored = try relaunch(state)
        XCTAssertEqual(restored.turns, state.turns)
        XCTAssertEqual(restored.design, second)
        XCTAssertEqual(restored.changes, state.changes)
        XCTAssertEqual(restored.previewSize(initial: .medium), state.previewSize(initial: .medium))
        XCTAssertTrue(restored.canSave)
        XCTAssertNil(restored.errorMessage)
        XCTAssertTrue(restored.undo("undo"))
        XCTAssertEqual(restored.design, first)
    }

    func testInterruptedBuildWaitsForThePersonAndNeverRepeats() throws {
        var state = try built()
        let settled = try XCTUnwrap(state.design)
        let turn = try XCTUnwrap(state.send("make it blue"))
        state.begin(turn)
        state.setStreamingReply("Half a rep", to: turn.id)
        var partial = settled
        partial.name = "Half built"
        state.setPartialDesign(partial)

        var restored = try relaunch(state)
        XCTAssertFalse(restored.isGenerating, "Opening a chat must not look or act like a running build.")
        XCTAssertEqual(restored.errorMessage, ChatCompletion.closedMessage)
        XCTAssertEqual(restored.design, settled)
        XCTAssertEqual(restored.turns.count, 2)
        XCTAssertNil(restored.turns.last?.reply)
        XCTAssertFalse(restored.canSave)

        // Closing Sill again before deciding changes nothing.
        restored = try relaunch(restored)
        XCTAssertEqual(restored.turns.count, 2)

        let again = try XCTUnwrap(restored.retry())
        XCTAssertEqual(again.id, turn.id)
        restored.begin(again)
        XCTAssertEqual(restored.lastRequest?.prompt, "make it blue")
        XCTAssertEqual(restored.lastRequest?.earlier, ["a quiet note"])
        restored.complete(again.id, result: .init(design: partial, reply: "Blue now."))
        XCTAssertEqual(restored.turns.map(\.prompt), ["a quiet note", "make it blue"])
        XCTAssertEqual(restored.changes, state.changes + 1)
    }

    /// A follow-up typed while the first request ran is not that request.
    func testInterruptedTurnAndTypedFollowUpStayApart() throws {
        var state = WidgetChatState()
        state.begin(try XCTUnwrap(state.send("a tide clock")))
        for isStopped in [false, true] {
            if isStopped { state.stopKeepingTurn() }
            var kept = draft(state, prompt: "make it blue")
            kept.attachment = .init(name: "Photo", assetID: "follow-up")
            kept.turnPhoto = .init(name: "Photo", assetID: "first")
            let read = try reread(kept)
            XCTAssertEqual(read.prompt, "make it blue")
            XCTAssertEqual(read.attachment?.assetID, "follow-up")
            XCTAssertEqual(read.turnPhoto?.assetID, "first")
            var restored = WidgetChatState(restoring: read.chat)
            XCTAssertEqual(restored.errorMessage, isStopped ? ChatCompletion.stoppedMessage : ChatCompletion.closedMessage)
            XCTAssertEqual(restored.retry()?.prompt, "a tide clock")
        }
    }

    /// Try again keeps the turn, so only the attempt tells a late answer of the
    /// stopped build from the one that runs now.
    func testStoppedAttemptStaysOutOfItsRetry() throws {
        var state = WidgetChatState()
        let turn = try XCTUnwrap(state.send("a tide clock"))
        let stopped = try XCTUnwrap(state.begin(turn))
        XCTAssertTrue(state.isCurrent(stopped))
        state.stopKeepingTurn()
        XCTAssertFalse(state.isCurrent(stopped), "Nothing may land between Stop and Try again.")

        let again = try XCTUnwrap(state.retry())
        let retry = try XCTUnwrap(state.begin(again))
        XCTAssertEqual(again.id, turn.id)
        XCTAssertFalse(state.isCurrent(stopped))
        XCTAssertTrue(state.isCurrent(retry))
        XCTAssertTrue(state.isGenerating)

        state.complete(again.id, result: .init(design: try fixture("note"), reply: "Ready."))
        XCTAssertFalse(state.isCurrent(retry))
        XCTAssertEqual(state.turns.count, 1)
        XCTAssertEqual(state.changes, 0)
    }

    func testStopThatReturnsTheSentenceEndsItsAttempt() throws {
        var state = WidgetChatState()
        let stopped = try XCTUnwrap(state.begin(try XCTUnwrap(state.send("a tide clock"))))
        XCTAssertEqual(state.stop(), "a tide clock")
        let next = try XCTUnwrap(state.begin(try XCTUnwrap(state.send("a tide clock"))))
        XCTAssertFalse(state.isCurrent(stopped))
        XCTAssertTrue(state.isCurrent(next))
    }

    func testFailedBuildKeepsItsReasonAndCanBeReworded() throws {
        var state = WidgetChatState()
        state.begin(try XCTUnwrap(state.send("a tide clock")))
        state.fail("Connection lost")
        var restored = try relaunch(state)
        XCTAssertEqual(restored.errorMessage, "Connection lost")
        XCTAssertEqual(restored.editFailedPrompt(), "a tide clock")
        XCTAssertTrue(restored.turns.isEmpty)
        XCTAssertFalse(restored.isUnfinished)
    }

    func testStoppingOrRewordingAnAnswerRetainsItsQuestionPhoto() throws {
        var state = WidgetChatState()
        let first = try XCTUnwrap(state.send("show this photo"))
        state.begin(first)
        state.ask(first.id, ChatQuestion(text: "Which size?", options: ["Small", "Large"]))
        state.begin(try XCTUnwrap(state.send("Large")))
        XCTAssertEqual(state.stop(), "Large")
        XCTAssertTrue(state.keepsTurnPhoto)
        var saved = draft(state, prompt: "Large")
        saved.turnPhoto = .init(name: "Photo", assetID: "original")
        let loaded = try reread(saved)
        XCTAssertTrue(loaded.assetIDs.contains("original"))
        var resumed = WidgetChatState(restoring: loaded.chat)
        resumed.begin(try XCTUnwrap(resumed.send("Small")))
        resumed.fail("Offline")
        XCTAssertEqual(resumed.editFailedPrompt(), "Small")
        XCTAssertTrue(resumed.keepsTurnPhoto)

        var unrelated = WidgetChatState()
        unrelated.begin(try XCTUnwrap(unrelated.send("new request")))
        _ = unrelated.stop()
        XCTAssertFalse(unrelated.keepsTurnPhoto)
    }

    func testRemovedAnswerDoesNotReplaceTheOriginalQuestionPhoto() throws {
        let original = ChatDraft.Attachment(name: "A", assetID: "photo-a")
        let replacement = ChatDraft.Attachment(name: "B", assetID: "photo-b")
        var state = WidgetChatState()
        let first = try XCTUnwrap(state.send("use this picture"))
        state.begin(first)
        state.ask(first.id, ChatQuestion(text: "How?", options: []), photo: original)
        state.begin(try XCTUnwrap(state.send("try this instead")))
        var pending = draft(state)
        pending.turnPhoto = replacement
        let stored = try reread(pending)
        XCTAssertEqual(stored.assetIDs, ["photo-a", "photo-b"])
        XCTAssertEqual(stored.turnPhoto, replacement)
        XCTAssertEqual(state.stop(), "try this instead")
        XCTAssertEqual(state.questionPhoto, original)

        var resumed = WidgetChatState(restoring: stored.chat)
        XCTAssertEqual(resumed.editFailedPrompt(), "try this instead")
        XCTAssertEqual(resumed.questionPhoto, original)
        let answer = try XCTUnwrap(resumed.send("as a background"))
        resumed.begin(answer)
        resumed.complete(answer.id, result: .init(design: try fixture("note"), reply: "Done"))
        XCTAssertNil(resumed.questionPhoto)
    }

    func testReplacingFailedAnswerUsesQuestionPhotoWhileRetryKeepsAnswerPhoto() throws {
        let original = ChatDraft.Attachment(name: "A", assetID: "photo-a")
        let replacement = ChatDraft.Attachment(name: "B", assetID: "photo-b")
        var state = WidgetChatState()
        let first = try XCTUnwrap(state.send("use this picture"))
        state.begin(first)
        state.ask(first.id, ChatQuestion(text: "How?", options: ["Background"]), photo: original)
        let answer = try XCTUnwrap(state.send("use this one instead"))
        state.begin(answer)
        var failed = state
        failed.fail("Offline")
        var stopped = state
        stopped.stopKeepingTurn()
        for interrupted in [failed, stopped, state] {
            var saved = draft(interrupted, prompt: "Background")
            saved.turnPhoto = replacement
            let stored = try reread(saved)
            var resumed = WidgetChatState(restoring: stored.chat)
            XCTAssertNil(resumed.send(" "))
            XCTAssertEqual(resumed.retry()?.id, answer.id)
            XCTAssertEqual(stored.turnPhoto, replacement)
            XCTAssertFalse(resumed.shouldRestoreQuestionPhoto(hasNewAttachment: false))
            resumed.begin(answer)
            resumed.fail("Offline")
            XCTAssertFalse(resumed.shouldRestoreQuestionPhoto(hasNewAttachment: true))
            XCTAssertTrue(resumed.shouldRestoreQuestionPhoto(hasNewAttachment: false))
            XCTAssertNotNil(resumed.send(stored.prompt))
            XCTAssertEqual(resumed.questionPhoto, original)
            XCTAssertFalse(resumed.turns.contains { $0.id == answer.id })
        }

        var plain = WidgetChatState()
        plain.begin(try XCTUnwrap(plain.send("use this picture")))
        plain.fail("Offline")
        XCTAssertTrue(plain.shouldRestoreQuestionPhoto(hasNewAttachment: false))
        XCTAssertNil(plain.questionPhoto)
    }

    func testQuestionIsStillAnsweredAfterRelaunch() throws {
        var state = WidgetChatState()
        let turn = try XCTUnwrap(state.send("the score"))
        state.begin(turn)
        state.ask(turn.id, ChatQuestion(text: "Which team?", options: ["Reds", "Blues"]))

        var restored = try relaunch(state)
        XCTAssertEqual(restored.question, ChatQuestion(text: "Which team?", options: ["Reds", "Blues"]))
        XCTAssertNil(restored.errorMessage)

        // Closed once more while the answer was being worked on.
        restored.begin(try XCTUnwrap(restored.send("Reds")))
        restored = try relaunch(restored)
        restored.begin(try XCTUnwrap(restored.retry()))
        XCTAssertEqual(restored.lastRequest?.prompt, "the score")
        XCTAssertEqual(restored.lastRequest?.answers, [ChatAnswer(question: "Which team?", answer: "Reds")])
    }

    func testEditKeepsTheSavedDesignApart() throws {
        let saved = try fixture("note")
        var state = WidgetChatState(original: saved, turns: [WidgetChatTurn(id: UUID(), prompt: "a note", reply: "Ready.")])
        var changed = saved
        changed.name = "Changed"
        let turn = try XCTUnwrap(state.send("rename it"))
        state.begin(turn)
        state.complete(turn.id, result: .init(design: changed, reply: "Done."))

        let restored = try relaunch(state)
        XCTAssertEqual(restored.original, saved)
        XCTAssertEqual(restored.design, changed)
        XCTAssertTrue(restored.hasChanges)

        var orphan = draft(state)
        orphan.widgetID = "deleted"
        let detached = WidgetChatState(restoring: orphan.detachedFromWidget().chat)
        XCTAssertNil(detached.original)
        XCTAssertEqual(detached.design, changed)
        XCTAssertTrue(detached.canSave)
    }

    func testAssetIDsCoverEveryPhotoIncludingUndo() throws {
        var state = try built()
        let plain = try XCTUnwrap(state.design)
        for id in ["old-photo", "new-photo"] {
            let turn = try XCTUnwrap(state.send("use \(id)"))
            state.begin(turn)
            state.complete(turn.id, result: .init(design: plain.featuringPhoto(assetID: id), reply: "Done."))
        }
        var kept = draft(state)
        kept.attachment = .init(name: "Photo", assetID: "waiting")
        kept.turnPhoto = .init(name: "Photo", assetID: "asked")
        kept.pictures = ["turn": "shown"]
        XCTAssertTrue(kept.assetIDs.isSuperset(of: ["old-photo", "new-photo", "waiting", "asked", "shown"]))
    }

    // MARK: One chat on two devices

    /// Stands in for DataKit's history merge, which has its own tests.
    private func history(_ older: [WidgetChatTurn], _ newer: [WidgetChatTurn]) -> [WidgetChatTurn] {
        let known = Set(newer.map(\.id))
        let shared = zip(older, newer).prefix { $0.id == $1.id }.count
        return newer[..<shared] + older[shared...].filter { !known.contains($0.id) } + newer[shared...]
    }

    private func join(
        _ draft: ChatDraft, _ other: ChatDraft, keepsThisDesign: Bool = false
    ) -> (draft: ChatDraft, copy: ChatDraft?) {
        draft.joined(with: other, keepsThisDesign: keepsThisDesign, history: history) { "copy of \($0)" }
    }

    private func continued(_ start: WidgetChatState, _ prompt: String, name: String) throws -> WidgetChatState {
        var state = start
        var design = try XCTUnwrap(start.design)
        design.name = name
        let turn = try XCTUnwrap(state.send(prompt))
        state.begin(turn)
        state.complete(turn.id, result: .init(design: design, reply: "Done."))
        return state
    }

    private func failed(_ start: WidgetChatState, _ prompt: String) throws -> WidgetChatState {
        var state = start
        state.begin(try XCTUnwrap(state.send(prompt)))
        state.fail("No connection.")
        return state
    }

    func testClearingTextDuringAPhotoLoadPreservesUnseenTurnsAndPhotos() throws {
        let local = draft(WidgetChatState(), prompt: "unsent")
        var arrived = draft(try built("from the tablet"), prompt: "next change")
        arrived.attachment = .init(name: "Cloud", assetID: "photo")
        let written = join(local, arrived, keepsThisDesign: true).draft
        let disk = try reread(written)
        let kept = try XCTUnwrap(written.afterClearingLocalEdits(onDisk: disk, arrived: arrived))
        XCTAssertEqual(kept, arrived)
        XCTAssertEqual(kept.chat.turns.first?.prompt, "from the tablet")
        XCTAssertTrue(kept.assetIDs.contains("photo"))

        var newer = arrived
        newer.prompt = "later edit"
        XCTAssertEqual(written.afterClearingLocalEdits(onDisk: newer, arrived: arrived), newer)
        XCTAssertNil(written.afterClearingLocalEdits(onDisk: nil, arrived: arrived))
        XCTAssertNil(local.afterClearingLocalEdits(onDisk: local, arrived: nil))
    }

    func testBothSidesOfAChatAreKept() throws {
        let start = try built()
        let phone = draft(try continued(start, "bluer", name: "Blue"), prompt: "and a moon")
        let pad = draft(try continued(start, "greener", name: "Green"))
        let (both, copy) = join(pad, phone)
        XCTAssertNil(copy)
        XCTAssertEqual(both.chat.turns.map(\.prompt), ["a quiet note", "bluer", "greener"])
        XCTAssertEqual(both.chat.design?.name, "Green")
        XCTAssertEqual(both.prompt, "and a moon")
        XCTAssertEqual(join(both, phone).draft, both, "Joining again adds nothing.")
        var restored = WidgetChatState(restoring: try reread(both).chat)
        XCTAssertTrue(restored.undo("undo"))
        XCTAssertEqual(restored.design?.name, "Blue")
    }

    /// Typing on a device that is behind must not bring the older design back.
    func testTheCopyThatWentFurtherDecidesTheDesign() throws {
        let start = try built()
        let ahead = draft(try continued(start, "bluer", name: "Blue"))
        let typing = draft(start, prompt: "add a clock")
        for (both, copy) in [join(typing, ahead), join(ahead, typing)] {
            XCTAssertNil(copy)
            XCTAssertEqual(both.chat.design?.name, "Blue")
            XCTAssertEqual(both.chat.turns.count, 2)
            XCTAssertEqual(both.prompt, "add a clock")
        }
        XCTAssertNotEqual(join(typing, ahead, keepsThisDesign: true).draft.chat.design?.name, "Blue")
    }

    func testTwoUnsentTextsShareTheComposerWhenTheyFit() throws {
        let start = try built()
        let (both, copy) = join(draft(start, prompt: "with a clock"), draft(start, prompt: "make it blue"))
        XCTAssertNil(copy)
        XCTAssertEqual(both.prompt, "with a clock\nmake it blue")
        XCTAssertEqual(join(both, draft(start, prompt: "make it blue")).draft.prompt, both.prompt)
        // One side only typed on.
        XCTAssertEqual(join(draft(start, prompt: "make it"), draft(start, prompt: "make it blue")).draft.prompt, "make it blue")
    }

    func testUnsentWorkThatDoesNotFitBecomesItsOwnChat() throws {
        let start = try built()
        var phone = draft(start, prompt: "use this")
        phone.attachment = .init(name: "Photo", assetID: "phone-photo")
        phone.reservation = .init(id: UUID(), createdAt: .now)
        var pad = draft(start, prompt: "or this")
        pad.attachment = .init(name: "Photo", assetID: "pad-photo")
        let (both, copy) = join(pad, phone)
        XCTAssertEqual(both, pad)
        let kept = try XCTUnwrap(copy)
        XCTAssertNotEqual(kept.id, pad.id)
        XCTAssertEqual(kept.prompt, "use this")
        XCTAssertEqual(kept.attachment, phone.attachment)
        XCTAssertEqual(kept.chat, phone.chat)
        XCTAssertNil(kept.reservation, "A copy must not give a build back a second time.")
        XCTAssertEqual(join(pad, phone).copy, kept, "Every device makes the same copy.")

        let long = String(repeating: "blue ", count: 60)
        let longer = String(repeating: "green ", count: 60)
        XCTAssertNotNil(join(draft(start, prompt: long), draft(start, prompt: longer)).copy, "Sending would cut it off.")
    }

    func testAnEqualOlderSentenceIsNoProofThatTextWasSent() throws {
        let start = try built("make it blue")
        let typed = draft(start, prompt: "make it blue")
        let newer = draft(try continued(start, "rounder", name: "Round"))
        XCTAssertEqual(join(newer, typed).draft.prompt, "make it blue")
        // Sent since, by the other device.
        let sent = draft(try continued(start, "make it blue", name: "Blue"))
        XCTAssertEqual(join(sent, typed).draft.prompt, "")
        // The same words, but the photo never went along.
        var withPhoto = typed
        withPhoto.attachment = .init(name: "Photo", assetID: "new")
        XCTAssertEqual(join(sent, withPhoto).draft.attachment, withPhoto.attachment)
    }

    func testAFailedTurnCanStillBeSentAfterTheOtherSideWentOn() throws {
        let start = try built()
        var phone = draft(try failed(start, "add a moon"))
        phone.turnPhoto = .init(name: "Photo", assetID: "moon")
        let pad = draft(try continued(start, "greener", name: "Green"))
        let (both, copy) = join(pad, phone)
        XCTAssertNil(copy)
        XCTAssertEqual(both.chat.turns.map(\.prompt), ["a quiet note", "greener"])
        XCTAssertEqual(both.prompt, "add a moon")
        XCTAssertEqual(both.attachment, phone.turnPhoto)
    }

    func testTheNewerFailedTurnKeepsItsRetry() throws {
        let start = try built()
        let phone = draft(try continued(start, "bluer", name: "Blue"))
        let pad = draft(try failed(try continued(start, "greener", name: "Green"), "add a moon"))
        var restored = WidgetChatState(restoring: join(pad, phone).draft.chat)
        XCTAssertEqual(restored.errorMessage, "No connection.")
        XCTAssertEqual(restored.retry()?.prompt, "add a moon")
    }

    func testATurnFinishedElsewhereNeedsNoRetry() throws {
        let stopped = try failed(try built(), "add a moon")
        var finished = stopped
        let turn = try XCTUnwrap(finished.retry())
        finished.begin(turn)
        finished.complete(turn.id, result: .init(design: try fixture("note"), reply: "Done."))
        let (both, copy) = join(draft(stopped), draft(finished))
        XCTAssertNil(copy)
        XCTAssertNil(both.chat.unfinishedTurnID)
        XCTAssertEqual(both.chat.turns.map(\.reply), ["Ready.", "Done."])
        XCTAssertEqual(both.prompt, "")
    }

    func testRunningBuildIsToldApartFromAStoppedOne() throws {
        var state = WidgetChatState()
        let turn = try XCTUnwrap(state.send("a clock"))
        state.begin(turn)
        XCTAssertTrue(draft(state).isBuilding)
        XCTAssertFalse(draft(try relaunch(state)).isBuilding)
        state.fail("No connection.")
        XCTAssertFalse(draft(state).isBuilding)
    }

    func testNewerFormatIsRefusedAndMissingOptionalsAreNot() throws {
        let data = try JSONEncoder().encode(draft(WidgetChatState(), prompt: "hello"))
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["format"] as? Int, 1)
        XCTAssertNil(object["attachment"])
        object["somethingNew"] = true
        XCTAssertNoThrow(try JSONDecoder().decode(ChatDraft.self, from: JSONSerialization.data(withJSONObject: object)))
        object["format"] = 2
        XCTAssertThrowsError(try JSONDecoder().decode(ChatDraft.self, from: JSONSerialization.data(withJSONObject: object)))
    }

    func testTypingIsToldApartFromOtherChanges() throws {
        let one = draft(try built(), prompt: "ma")
        var two = one
        two.prompt = "make"
        two.updatedAt = .now
        XCTAssertTrue(two.differsOnlyInTyping(from: one))
        XCTAssertFalse(two.hasSameContent(as: one))
        two.attachment = .init(name: "Photo", assetID: nil)
        XCTAssertFalse(two.differsOnlyInTyping(from: one))
    }

    private func fixture(_ name: String) throws -> WidgetDesign {
        let url = try XCTUnwrap(Bundle.module.url(
            forResource: name, withExtension: "json", subdirectory: "Fixtures/examples"
        ))
        return try JSONDecoder().decode(WidgetDesign.self, from: Data(contentsOf: url))
    }
}
