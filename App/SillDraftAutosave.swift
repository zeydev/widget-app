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
    /// What is on disk. Nil while nothing is.
    private(set) var stored: ChatDraft?
    private var typing: Task<Void, Never>?
    private var isClosed = false

    init(session: SillChatSession, library: WidgetLibrary, stored: ChatDraft? = nil, onFailure: @escaping () -> Void) {
        self.session = session
        self.library = library
        self.stored = stored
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
                try library.saveDraft(draft)
                stored = draft
            } else if let id = stored?.id {
                try library.removeDraft(id: id)
                stored = nil
            }
            return true
        } catch {
            // `stored` is unchanged, so the next change or flush tries again.
            onFailure()
            return false
        }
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
