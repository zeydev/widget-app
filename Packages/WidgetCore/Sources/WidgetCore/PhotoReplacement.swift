import Foundation
import SharedStore

/// Puts a picked photo in the message box in place of an earlier one. The
/// earlier photo goes away only after the new one is on disk and the kept chat
/// names it, so a photo that turns out to be unusable never costs a good one.
public enum PhotoReplacement {
    public struct Picked: Equatable, Sendable {
        public let attachment: ChatDraft.Attachment
        public let jpeg: Data?
        /// False only without an earlier photo. The new one then waits in memory.
        public let isStored: Bool
    }

    public enum Refusal: Equatable, Sendable {
        /// Not a picture Sill can open.
        case unreadable
        /// The picture is fine, but could not be written.
        case notStored
    }

    /// Nil when the new photo was taken over. Otherwise nothing changed.
    ///
    /// `allowsNameOnly` is for the Files picker, where a file that is no picture
    /// is still attached by its name. `adopt` puts the photo in the message box
    /// and returns whether the kept chat on disk is up to date with it.
    public static func replace(
        _ earlier: ChatDraft.Attachment?, name: String, jpeg: Data?, allowsNameOnly: Bool,
        assets: AssetStore?, adopt: (Picked) -> Bool
    ) -> Refusal? {
        guard let jpeg else {
            guard allowsNameOnly else { return .unreadable }
            finish(earlier, assets: assets, isKept: adopt(
                Picked(attachment: .init(name: name, assetID: nil), jpeg: nil, isStored: true)
            ))
            return nil
        }
        let id = UUID().uuidString.lowercased()
        let isStored = (try? assets?.writeAsset(id: id, jpeg: jpeg)) != nil
        guard isStored || earlier == nil else { return .notStored }
        finish(earlier, assets: assets, isKept: adopt(
            Picked(attachment: .init(name: name, assetID: id), jpeg: jpeg, isStored: isStored)
        ))
        return nil
    }

    /// While the chat on disk still names the earlier photo, its file stays. The
    /// cleanup after a later save removes it.
    private static func finish(_ earlier: ChatDraft.Attachment?, assets: AssetStore?, isKept: Bool) {
        if isKept, let id = earlier?.assetID { assets?.removeAsset(id: id) }
    }
}
