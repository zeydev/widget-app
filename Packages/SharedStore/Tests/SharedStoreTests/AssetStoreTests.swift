import Foundation
import XCTest
@testable import SharedStore

final class AssetStoreTests: XCTestCase {
    private var directory: URL!
    private var store: AssetStore!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appending(path: "asset-store-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        store = AssetStore(directory: directory)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testWriteAndReadRoundTripFromFreshInstance() throws {
        let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 0xFF, 0xD9])

        try store.writeAsset(id: "photo-1", jpeg: jpeg)

        XCTAssertEqual(store.readAsset(id: "photo-1"), jpeg)
        XCTAssertEqual(AssetStore(directory: directory).readAsset(id: "photo-1"), jpeg)
    }

    func testWriteAssetOverByteCapThrows() throws {
        let overCap = Data(repeating: 0xFF, count: PhotoEncoding.maxBytes + 1)

        XCTAssertThrowsError(try store.writeAsset(id: "too-big", jpeg: overCap)) { error in
            XCTAssertEqual(error as? SharedStoreError, .writeFailed)
        }
        XCTAssertNil(store.readAsset(id: "too-big"), "an over-cap write must not store a file")
    }

    func testMissingAssetReadsAsNil() {
        XCTAssertNil(store.readAsset(id: "missing"))
    }

    func testRemoveAsset() throws {
        try store.writeAsset(id: "photo-1", jpeg: Data([1, 2, 3]))

        store.removeAsset(id: "photo-1")

        XCTAssertNil(store.readAsset(id: "photo-1"), "a removed asset must read as nil")
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: store.assetURL(id: "photo-1").path)
        )
    }

    func testOrphanSweepKeepsReferencedAndRemovesOthers() throws {
        try store.writeAsset(id: "a", jpeg: Data([0xA]))
        try store.writeAsset(id: "b", jpeg: Data([0xB]))
        try store.writeAsset(id: "c", jpeg: Data([0xC]))

        store.removeOrphans(keeping: ["a"])

        XCTAssertEqual(store.readAsset(id: "a"), Data([0xA]))
        XCTAssertNil(store.readAsset(id: "b"))
        XCTAssertNil(store.readAsset(id: "c"))
        XCTAssertTrue(
            FileManager.default.fileExists(atPath: store.assetURL(id: "a").path)
        )
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: store.assetURL(id: "b").path)
        )
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: store.assetURL(id: "c").path)
        )
    }

    func testOrphanSweepKeepingNothingDeletesEveryJPG() throws {
        try store.writeAsset(id: "a", jpeg: Data([0xA]))
        try store.writeAsset(id: "b", jpeg: Data([0xB]))
        try Data([0xC]).write(to: store.assetsDirectory.appending(path: "orphan.JPG"))

        store.removeOrphans(keeping: [])

        XCTAssertNil(store.readAsset(id: "a"))
        XCTAssertNil(store.readAsset(id: "b"))
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: store.assetsDirectory.appending(path: "orphan.JPG").path),
            "an uppercase .JPG orphan must be swept too"
        )
    }

    func testOrphanSweepWithoutAssetsDirectoryDoesNotCrash() {
        let bare = AssetStore(directory: directory.appending(path: "bare-\(UUID().uuidString)"))

        bare.removeOrphans(keeping: [])

        XCTAssertFalse(FileManager.default.fileExists(atPath: bare.assetsDirectory.path))
    }

    func testOrphanSweepLeavesNonJPGFilesAlone() throws {
        try store.writeAsset(id: "a", jpeg: Data([0xA]))
        let sentinel = store.assetsDirectory.appending(path: "keep.txt")
        try Data([0x54]).write(to: sentinel)

        store.removeOrphans(keeping: [])

        XCTAssertTrue(FileManager.default.fileExists(atPath: sentinel.path))
        XCTAssertNil(store.readAsset(id: "a"))
    }

    func testOrphanSweepSanitizesReferencedIDs() throws {
        try store.writeAsset(id: "x/y", jpeg: Data([0x58]))

        store.removeOrphans(keeping: ["x/y"])

        XCTAssertEqual(store.readAsset(id: "x/y"), Data([0x58]))
    }

    func testOrphanSweepKeepsSanitizedFileForUnsanitizedReference() throws {
        // Symmetric case: the file on disk uses the sanitized stem (here
        // written raw, not through writeAsset) while the reference passed
        // to the sweep is still unsanitized. The sweep sanitizes both
        // sides, so the file survives.
        try FileManager.default.createDirectory(
            at: store.assetsDirectory, withIntermediateDirectories: true
        )
        let rawURL = store.assetsDirectory.appending(path: "x_y.jpg")
        try Data([0x58]).write(to: rawURL)

        store.removeOrphans(keeping: ["x/y"])

        XCTAssertTrue(FileManager.default.fileExists(atPath: rawURL.path))
        XCTAssertEqual(store.readAsset(id: "x/y"), Data([0x58]))
    }

    func testAssetURLStaysInsideAssetsDirectory() {
        let assetsPath = store.assetsDirectory.standardizedFileURL.path
        let assetPath = store.assetURL(id: "../evil").standardizedFileURL.path

        XCTAssertTrue(
            assetPath.hasPrefix(assetsPath + "/"),
            "\(assetPath) must stay inside \(assetsPath)"
        )
    }

    func testMissingAppGroupIsNil() {
        XCTAssertNil(AssetStore(appGroup: nil))
        XCTAssertNil(AssetStore(appGroup: ""))
    }
}
