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

    func testOrphanSweepSanitizesReferencedIDs() throws {
        try store.writeAsset(id: "x/y", jpeg: Data([0x58]))

        store.removeOrphans(keeping: ["x/y"])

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
