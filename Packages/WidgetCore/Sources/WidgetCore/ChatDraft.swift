import Foundation

/// A picture downloaded during generation is not in the stored draft yet.
/// A chat holds it until the design takes over. Publications in between
/// must protect all such files, including pictures from parallel builds.
@MainActor
public final class PendingChatPhoto {
    private struct Entry { weak var photo: PendingChatPhoto? }
    private static var entries: [Entry] = []

    public let id: String

    public init(id: String) {
        self.id = id
        Self.entries.removeAll { $0.photo == nil }
        Self.entries.append(Entry(photo: self))
    }

    public static var assetIDs: Set<String> {
        Set(entries.compactMap { $0.photo?.id })
    }
}

/// An unfinished chat as it is kept on this iPhone: a new widget that was never
/// saved, or changes to a saved one that were not saved yet. The saved widget
/// itself is never touched by it.
///
/// This is the stored format, and the one other devices read. New fields must be
/// optional. A change older builds would misread needs a higher `Format.current`.
public struct ChatDraft: Codable, Equatable, Identifiable, Sendable {
    public static let kind = "chatDrafts"

    /// Refuses drafts from a newer format instead of guessing. The store keeps
    /// a row it cannot decode, so the newer app can still open it.
    public struct Format: Codable, Equatable, Sendable {
        public static let current = 1
        public let number: Int

        public init() { number = Self.current }

        public init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            number = try container.decode(Int.self)
            guard (1...Self.current).contains(number) else {
                throw DecodingError.dataCorruptedError(
                    in: container, debugDescription: "Unknown chat draft format \(number)"
                )
            }
        }

        public func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(number)
        }
    }

    /// Something picked in the composer. Without an asset it is a file Sill
    /// could not open as a picture.
    public struct Attachment: Codable, Equatable, Sendable {
        public var name: String
        public var assetID: String?

        public init(name: String, assetID: String?) {
            self.name = name
            self.assetID = assetID
        }
    }

    /// The build or change set aside for the running generation. Given back
    /// when the chat is recovered, because that generation never finished.
    public struct Reservation: Codable, Equatable, Sendable {
        public var id: UUID
        public var createdAt: Date

        public init(id: UUID, createdAt: Date) {
            self.id = id
            self.createdAt = createdAt
        }
    }

    public private(set) var format = Format()
    /// Lowercase UUID, the same for the life of the chat. A new widget is saved
    /// under this id.
    public let id: String
    /// The saved widget being edited. Nil for a new one.
    public var widgetID: String?
    public var updatedAt: Date
    /// What was picked before the first design existed.
    public var size: WidgetSize
    public var sizes: [WidgetSize]
    /// How many turns the saved widget already had when the edit began.
    public var savedTurns: Int
    /// Typed but not sent.
    public var prompt: String
    /// Attached but not sent.
    public var attachment: Attachment?
    /// The photo that belongs to the unfinished turn or the open question.
    public var turnPhoto: Attachment?
    /// Photo asset per turn id, for the transcript.
    public var pictures: [String: String]
    public var reservation: Reservation?
    public var chat: WidgetChatState.Snapshot

    public init(
        id: String, widgetID: String?, updatedAt: Date, size: WidgetSize, sizes: [WidgetSize],
        savedTurns: Int = 0, prompt: String = "", attachment: Attachment? = nil,
        turnPhoto: Attachment? = nil, pictures: [String: String] = [:],
        reservation: Reservation? = nil, chat: WidgetChatState.Snapshot
    ) {
        self.id = id
        self.widgetID = widgetID
        self.updatedAt = updatedAt
        self.size = size
        self.sizes = sizes
        self.savedTurns = savedTurns
        self.prompt = prompt
        self.attachment = attachment
        self.turnPhoto = turnPhoto
        self.pictures = pictures
        self.reservation = reservation
        self.chat = chat
    }

    /// Every photo needed to continue, undo steps included.
    public var assetIDs: Set<String> {
        var ids = Set(pictures.values)
        ids.formUnion([attachment?.assetID, turnPhoto?.assetID, chat.questionPhoto?.assetID].compactMap { $0 })
        for design in [chat.design, chat.original].compactMap({ $0 }) + chat.earlier.map(\.design) {
            ids.formUnion(design.referencedAssetIDs)
        }
        return ids
    }

    /// Whether only the typed text or the time differs. Typing is written a
    /// little later than everything else.
    public func differsOnlyInTyping(from other: ChatDraft) -> Bool {
        var copy = other
        copy.prompt = prompt
        copy.updatedAt = updatedAt
        return self == copy
    }

    public func hasSameContent(as other: ChatDraft) -> Bool {
        var copy = other
        copy.updatedAt = updatedAt
        return self == copy
    }

    /// What remains when this device clears its part of a draft. A newer
    /// row wins, including a deletion. Otherwise restore just the unseen
    /// edits that were joined into our last write while the chat was busy.
    public func afterClearingLocalEdits(onDisk: ChatDraft?, arrived: ChatDraft?) -> ChatDraft? {
        guard let onDisk, hasSameContent(as: onDisk) else { return onDisk }
        return arrived
    }

    /// True while the newest message is still being built here.
    public var isBuilding: Bool { chat.unfinishedTurnID != nil && chat.errorMessage == nil }

    /// One chat that went on in two places, as one. The copy with more finished
    /// turns decides what is on screen, otherwise this one does; the other
    /// design is one undo away. Text and photos nobody sent move to the
    /// composer. When both do not fit there, `copy` is a second chat with the
    /// rest, under an id every device works out the same way.
    ///
    /// - Parameters:
    ///   - keepsThisDesign: true while this copy is on screen and cannot be swapped.
    ///   - history: joins two transcripts, ending with the newer one's.
    public func joined(
        with other: ChatDraft, keepsThisDesign: Bool = false,
        history: (_ older: [WidgetChatTurn], _ newer: [WidgetChatTurn]) -> [WidgetChatTurn],
        stableID: (String) -> String
    ) -> (draft: ChatDraft, copy: ChatDraft?) {
        let otherIsAhead = !keepsThisDesign && other.answeredTurns.isStrictSuperset(of: answeredTurns)
        let base = otherIsAhead ? other : self
        let rest = otherIsAhead ? self : other
        var result = base
        result.updatedAt = max(updatedAt, other.updatedAt)
        result.reservation = reservation

        // A turn that failed on the other side goes back to being unsent.
        let failed = rest.chat.turns.last.flatMap { turn in
            turn.id == rest.chat.unfinishedTurnID && !base.chat.turns.contains { $0.id == turn.id } ? turn : nil
        }
        result.chat.turns = history(rest.chat.turns.filter { $0.id != failed?.id }, base.chat.turns)
        if let unfinished = base.chat.unfinishedTurnID {
            if rest.answeredTurns.contains(unfinished) {
                result.chat.unfinishedTurnID = nil
                result.chat.errorMessage = nil
                result.turnPhoto = nil
            } else if let index = result.chat.turns.firstIndex(where: { $0.id == unfinished }) {
                // Only the last turn can be tried again.
                result.chat.turns.append(result.chat.turns.remove(at: index))
            }
        }
        result.pictures = rest.pictures.merging(base.pictures) { $1 }

        if !otherIsAhead, let design = rest.chat.design, design != base.chat.design, design != base.chat.original {
            if base.chat.design == nil || base.chat.design == base.chat.original {
                result.chat.design = design
                result.chat.changes = max(base.chat.changes, rest.chat.changes)
                result.chat.earlier = rest.chat.earlier
            } else if !base.chat.earlier.contains(where: { $0.design == design }) {
                result.chat.earlier.append(.init(design: design, selection: rest.chat.selection))
            }
        }

        var unsent: [Unsent] = []
        if let failed {
            let photo = rest.pictures[failed.id.uuidString].map { Attachment(name: "Photo", assetID: $0) }
            unsent.append(Unsent(text: failed.prompt, photo: rest.turnPhoto ?? photo))
        }
        let restIDs = Set(rest.chat.turns.map(\.id))
        // Sent by the other side since, with the same photo.
        let wasSent = base.chat.turns.contains { turn in
            !restIDs.contains(turn.id) && turn.prompt == rest.unsent.text
                && (rest.attachment == nil || base.pictures[turn.id.uuidString] == rest.attachment?.assetID)
        }
        if !wasSent { unsent.append(rest.unsent) }
        var composer = base.unsent
        for item in unsent where !composer.covers(item) {
            if item.covers(composer) {
                composer = item
                continue
            }
            let text = [composer.text, item.text].filter { !$0.isEmpty }.joined(separator: "\n")
            let photosFit = composer.photo == nil || item.photo == nil || composer.photo == item.photo
            guard photosFit, text.count <= WidgetChatState.promptLimit else {
                let seed = [rest.id] + unsent.flatMap { [$0.text, $0.photo?.assetID ?? "", $0.photo?.name ?? ""] }
                return (result, rest.copied(id: stableID(seed.joined(separator: "\n"))))
            }
            composer = Unsent(text: text, photo: composer.photo ?? item.photo)
        }
        if composer != base.unsent {
            result.prompt = composer.text
            result.attachment = composer.photo
        }
        return (result, nil)
    }

    private struct Unsent: Equatable {
        var text: String
        var photo: Attachment?

        /// Nothing in `other` is missing here.
        func covers(_ other: Unsent) -> Bool {
            (other.text.isEmpty || text.contains(other.text)) && (other.photo == nil || photo == other.photo)
        }
    }

    private var unsent: Unsent {
        Unsent(text: prompt.trimmingCharacters(in: .whitespacesAndNewlines), photo: attachment)
    }

    private var answeredTurns: Set<UUID> {
        Set(chat.turns.filter { $0.reply != nil && $0.id != chat.unfinishedTurnID }.map(\.id))
    }

    private func copied(id: String) -> ChatDraft {
        ChatDraft(
            id: id, widgetID: widgetID, updatedAt: updatedAt, size: size, sizes: sizes,
            savedTurns: savedTurns, prompt: prompt, attachment: attachment,
            turnPhoto: turnPhoto, pictures: pictures, chat: chat
        )
    }

    /// The widget being edited is gone, for example deleted on another device.
    /// Its unsaved design goes on as a new widget instead of being lost.
    public func detachedFromWidget() -> ChatDraft {
        var copy = self
        copy.widgetID = nil
        copy.savedTurns = 0
        copy.chat.original = nil
        return copy
    }
}
