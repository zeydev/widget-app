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
