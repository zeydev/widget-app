import Foundation
import SharedStore
import XCTest
@testable import WidgetCore

/// The real asset files and the real draft format. Only the draft's own write
/// is a plain file here, so it can fail on purpose.
final class PhotoReplacementTests: XCTestCase {
    private var directory: URL!
    private var assets: AssetStore!
    private var draftWritesFail = false
    private var inComposer: ChatDraft.Attachment?

    private let good = Data([1, 2, 3])
    private let better = Data([4, 5, 6])
    /// The store refuses anything this large, on every try.
    private let unstorable = Data(count: PhotoEncoding.maxBytes + 1)

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        assets = AssetStore(directory: directory)
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: directory) }

    @MainActor
    func testPublishProtectsPicturesWhileTwoBuildsAreRunning() async throws {
        let first = UUID().uuidString
        let second = UUID().uuidString
        try assets.writeAsset(id: first, jpeg: good)
        try assets.writeAsset(id: second, jpeg: better)
        let running = PendingChatPhoto(id: first)
        do {
            let other = PendingChatPhoto(id: second)
            withExtendedLifetime(other) {
                assets.removeOrphans(keeping: PendingChatPhoto.assetIDs)
                XCTAssertEqual(assets.readAsset(id: second), better)
            }
        }
        withExtendedLifetime(running) {
            assets.removeOrphans(keeping: PendingChatPhoto.assetIDs)
            XCTAssertEqual(assets.readAsset(id: first), good)
            XCTAssertNil(assets.readAsset(id: second))
        }
    }

    private var draftURL: URL { directory.appendingPathComponent("draft.json") }

    private func pick(_ jpeg: Data?, name: String = "Photo", allowsNameOnly: Bool = false) -> PhotoReplacement.Refusal? {
        PhotoReplacement.replace(
            inComposer, name: name, jpeg: jpeg, allowsNameOnly: allowsNameOnly, assets: assets
        ) { picked in
            inComposer = picked.attachment
            return writeDraft(picked.isStored ? picked.attachment : nil)
        }
    }

    private func writeDraft(_ attachment: ChatDraft.Attachment?) -> Bool {
        var draft = ChatDraft(
            id: "5f0c7a52-8a55-4f0f-9f0e-0a4d6f4b1a11", widgetID: nil,
            updatedAt: Date(timeIntervalSince1970: 1_800_000_000),
            size: .medium, sizes: WidgetSize.standard, prompt: "make it blue", chat: WidgetChatState().snapshot
        )
        draft.attachment = attachment
        guard !draftWritesFail, let data = try? JSONEncoder().encode(draft) else { return false }
        return (try? data.write(to: draftURL, options: .atomic)) != nil
    }

    /// What a relaunch finds: the draft, and the photo it names.
    private func relaunched() throws -> (draft: ChatDraft, photo: Data?) {
        let draft = try JSONDecoder().decode(ChatDraft.self, from: Data(contentsOf: draftURL))
        return (draft, draft.attachment?.assetID.flatMap { assets.readAsset(id: $0) })
    }

    func testUnreadablePhotoKeepsTheEarlierOne() throws {
        XCTAssertNil(pick(good))
        let earlier = inComposer
        XCTAssertEqual(pick(nil), .unreadable)
        XCTAssertEqual(inComposer, earlier)
        XCTAssertEqual(try relaunched().draft.attachment, earlier)
        XCTAssertEqual(try relaunched().photo, good)
    }

    func testPhotoThatCannotBeStoredKeepsTheEarlierOneEveryTime() throws {
        XCTAssertNil(pick(good))
        let earlier = inComposer
        for _ in 0..<3 {
            XCTAssertEqual(pick(unstorable), .notStored)
            XCTAssertEqual(inComposer, earlier)
            // Typing goes on and is stored with the photo that is still there.
            XCTAssertTrue(writeDraft(inComposer))
            XCTAssertEqual(try relaunched().draft.prompt, "make it blue")
            XCTAssertEqual(try relaunched().photo, good)
        }
    }

    func testGoodPhotoReplacesTheEarlierOne() throws {
        XCTAssertNil(pick(good))
        let earlier = try XCTUnwrap(inComposer?.assetID)
        XCTAssertNil(pick(better))
        XCTAssertNotEqual(inComposer?.assetID, earlier)
        XCTAssertEqual(try relaunched().draft.attachment, inComposer)
        XCTAssertEqual(try relaunched().photo, better)
        XCTAssertNil(assets.readAsset(id: earlier))
    }

    func testEarlierFileStaysWhileTheDraftOnDiskNamesIt() throws {
        XCTAssertNil(pick(good))
        draftWritesFail = true
        XCTAssertNil(pick(better))
        XCTAssertEqual(try relaunched().photo, good)
    }

    func testFirstPhotoThatCannotBeStoredWaitsInTheComposer() throws {
        XCTAssertNil(pick(unstorable))
        XCTAssertNotNil(inComposer?.assetID)
        XCTAssertNil(try relaunched().draft.attachment, "The draft never names a photo that is not on disk.")
        XCTAssertEqual(try relaunched().draft.prompt, "make it blue")
    }

    func testFileThatIsNoPictureIsStillAttachedByName() throws {
        XCTAssertNil(pick(good))
        XCTAssertNil(pick(nil, name: "notes.pdf", allowsNameOnly: true))
        XCTAssertEqual(try relaunched().draft.attachment, .init(name: "notes.pdf", assetID: nil))
    }
}
