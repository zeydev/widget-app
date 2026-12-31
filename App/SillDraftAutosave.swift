import Foundation
import Observation
import WidgetCore

extension Notification.Name {
    /// Stored drafts changed outside the open chats. Post it on the main thread.
    static let sillChatDraftsDidChange = Notification.Name("sill.chatDraftsDidChange")
}

/// Writes one chat to disk as it changes, so closing Sill at any moment loses
/// at most the last few letters. It only writes; it never sends anything.
@MainActor
final class SillDraftAutosave {
    /// Typing waits this long, so a sentence is not one write per letter.
    private static let typingDelay: Duration = .milliseconds(300)

    private weak var session: SillChatSession?
    private let library: WidgetLibrary
    private let onFailure: () -> Void
    /// This chat as it was last written. Nil while nothing is on disk.
    private(set) var stored: ChatDraft?
    /// The row that write left. Anything else on disk came from another device.
    private(set) var written: ChatDraft?
    /// What another device added while this chat was open.
    private var arrived: ChatDraft?
    /// The row on disk holds more than the chat shows.
    var hasArrivals: Bool { arrived != nil }
    private var typing: Task<Void, Never>?
    private(set) var isClosed = false

    /// `written` is the row `stored` came from, when that was changed on the way in.
    init(
        session: SillChatSession, library: WidgetLibrary, stored: ChatDraft? = nil, written: ChatDraft? = nil,
        onFailure: @escaping () -> Void
    ) {
        self.session = session
        self.library = library
        self.stored = stored
        self.written = written ?? stored
        self.onFailure = onFailure
        observe()
    }

    /// Writes now whatever is not on disk yet. False when the draft on disk is
    /// not up to date afterwards.
    @discardableResult
    func flush() -> Bool {
        typing?.cancel()
        typing = nil
        guard !isClosed, let session else { return false }
        if session.attachment != nil, !session.isAttachmentStored { session.storeAttachment() }
        do {
            if var draft = session.unfinishedDraft {
                if let stored, stored.hasSameContent(as: draft) { return true }
                draft.updatedAt = .now
                (written, arrived) = try library.saveDraft(draft, over: written, joining: arrived, keepsThisDesign: true)
                stored = draft
                if arrived != nil {
                    // Shows both sides once this chat is free, such as after a build.
                    Task { @MainActor in NotificationCenter.default.post(name: .sillChatDraftsDidChange, object: nil) }
                }
            } else if stored != nil {
                try clearLocalEdits()
            }
            return true
        } catch {
            // `stored` is unchanged, so the next change or flush tries again.
            onFailure()
            return false
        }
    }

    /// Also used when leaving an empty chat before the typing observer ran.
    func clearLocalEdits() throws {
        guard let written else { return }
        let kept = try library.removeDraft(id: written.id, ifStill: written, preserving: arrived)
        stored = nil
        self.written = nil
        arrived = nil
        if kept {
            Task { @MainActor in NotificationCenter.default.post(name: .sillChatDraftsDidChange, object: nil) }
        }
    }

    /// Ends this chat with both sides joined on disk, and returns that row to
    /// open again. When it throws, the chat goes on as it was.
    func takeArrivals() throws -> ChatDraft? {
        guard flush(), let session else { throw CocoaError(.fileWriteUnknown) }
        var row = try library.chatDraft(id: session.draftID)
        if arrived != nil, var draft = session.unfinishedDraft {
            draft.updatedAt = .now
            row = try library.saveDraft(draft, over: written, joining: arrived, keepsThisDesign: false).row
        }
        close()
        return row
    }

    /// The chat was saved, discarded or replaced. Nothing may write it again.
    func close() {
        isClosed = true
        typing?.cancel()
        typing = nil
    }

    private func observe() {
        guard !isClosed, let session else { return }
        let draft = withObservationTracking {
            session.unfinishedDraft
        } onChange: { [weak self] in
            // Called before the change lands, so look again right after it.
            Task { @MainActor [weak self] in self?.observe() }
        }
        guard let draft, let stored, draft.differsOnlyInTyping(from: stored) else {
            // A chat that begins with typing waits too.
            if stored == nil, let draft, draft.chat.turns.isEmpty, draft.attachment == nil {
                waitForTyping()
            } else {
                flush()
            }
            return
        }
        if draft.prompt != stored.prompt { waitForTyping() }
    }

    private func waitForTyping() {
        guard typing == nil else { return }
        typing = Task { [weak self] in
            try? await Task.sleep(for: Self.typingDelay)
            guard !Task.isCancelled else { return }
            self?.flush()
        }
    }
}
