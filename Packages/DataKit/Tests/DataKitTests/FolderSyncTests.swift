import Foundation
import XCTest
import Supabase
@testable import DataKit

private struct Turn: Codable, Equatable, Identifiable {
  let id: String
  var reply: String?
}

private struct Widget: SyncRecord, Equatable {
  static let kind = "savedWidgets"
  let id: String
  var name = "Moon"
  var design = "d1"
  var photo: String?
  var chat: [Turn]?
}

private struct Version: SyncRecord, Equatable {
  static let kind = "widgetVersions"
  let id: String
  var widgetId: String
  var createdAt: Double
  var photo: String?
}

private struct Draft: SyncRecord, Equatable {
  static let kind = "chatDrafts"
  let id: String
  var widgetID: String?
  var prompt = ""
  var turns: [Turn] = []
  var photo: String?
  var isBuilding = false
  var reservation: String?
}

/// A photo folder, and a switch for what has been downloaded.
private final class Files: @unchecked Sendable {
  private let lock = NSLock()
  private var stored: [String: Data] = [:]
  private var hidden: Set<String> = []
  private var requested: Set<String> = []

  subscript(id: String) -> Data? {
    get { lock.withLock { stored[id] } }
    set { lock.withLock { stored[id] = newValue } }
  }
  func hide(_ name: String) { lock.withLock { _ = hidden.insert(name) } }
  func showAll() { lock.withLock { hidden = [] } }
  func isHidden(_ url: URL) -> Bool { lock.withLock { hidden.contains { url.path.contains($0) } } }
  func request(_ url: URL) { lock.withLock { _ = requested.insert(url.lastPathComponent) } }
  var requests: Set<String> { lock.withLock { requested } }
}

/// One phone or tablet: its own database and photos, and its view of the folder.
private struct Device {
  let name: String
  let store: LocalStore
  let photos = Files()
  let remote = Files()
  let root: URL

  init(_ name: String, _ root: URL, store: LocalStore? = nil) throws {
    self.name = name
    self.root = root
    self.store = try store ?? LocalStore(path: nil)
  }

  var files: FolderFiles {
    let remote = remote
    return FolderFiles(root: root, state: { remote.isHidden($0) ? .remote : .current }, requestDownload: { remote.request($0) })
  }

  @discardableResult
  func sync(owner: String? = nil, daysLater: Double = 0, isCurrent: @escaping @Sendable () -> Bool = { true }) throws -> FolderReport {
    let photos = photos
    var sync = FolderSync(
      store: store, files: files, kinds: Self.kinds,
      assets: FolderAssets(read: { photos[$0] }, write: { photos[$0] = $1 }),
      owner: owner ?? store.ownerId, device: name, isCurrent: isCurrent
    )
    sync.now = { Date(timeIntervalSinceNow: daysLater * 86_400) }
    return try sync.run()
  }

  static let kinds: [FolderKind] = [
    FolderKind(
      kind: Widget.kind,
      related: .init(kind: Version.kind, parentKey: "widgetId", orderKey: "createdAt", limit: 3),
      isReadable: { (try? JSONDecoder().decode(Widget.self, from: $0)) != nil },
      merge: { older, newer in
        combine(older, newer) { (older: Widget, newer: Widget) in
          var result = newer
          result.chat = FolderKind.mergeHistory(older: older.chat ?? [], newer: newer.chat ?? [])
          return (result, nil)
        }
      },
      assetIDs: photoIDs
    ),
    FolderKind(
      kind: Draft.kind, parent: .init(kind: Widget.kind, key: "widgetID"), deviceFields: ["reservation"],
      isReadable: { (try? JSONDecoder().decode(Draft.self, from: $0)) != nil },
      isSettled: { (try? JSONDecoder().decode(Draft.self, from: $0))?.isBuilding != true },
      merge: { older, newer in
        combine(older, newer) { (older: Draft, newer: Draft) in
          var result = newer
          result.turns = FolderKind.mergeHistory(older: older.turns, newer: newer.turns)
          // Two photos picked at the same time: the other one gets its own chat.
          guard let photo = older.photo, let mine = newer.photo, photo != mine else { return (result, nil) }
          return (result, Draft(id: FolderKind.stableID(older.id + photo), prompt: older.prompt, photo: photo))
        }
      },
      assetIDs: photoIDs
    ),
  ]

  private struct Photo: Decodable { let photo: String? }

  private static let photoIDs: @Sendable ([Data]) -> Set<String> = { payloads in
    Set(payloads.compactMap { try? JSONDecoder().decode(Photo.self, from: $0) }.compactMap(\.photo))
  }

  private static func combine<T: SyncRecord>(
    _ older: AnyJSON, _ newer: AnyJSON, _ merge: (T, T) -> (T, extra: T?)
  ) -> FolderKind.Merged? {
    guard let older = try? older.decoded(T.self), let newer = try? newer.decoded(T.self) else { return nil }
    let (result, extra) = merge(older, newer)
    guard let payload = try? AnyJSON(encoding: result) else { return nil }
    var extras: [String: AnyJSON] = [:]
    if let extra { extras[extra.id] = try? AnyJSON(encoding: extra) }
    return .init(payload, extras: extras)
  }

  func widget(_ id: String = "w") throws -> Widget? { try store.fetchAll(Widget.self).first { $0.id == id } }
  func draft(_ id: String = "d") throws -> Draft? { try store.fetchAll(Draft.self).first { $0.id == id } }
}

final class FolderSyncTests: XCTestCase {
  private var root = URL(fileURLWithPath: "/")

  override func setUpWithError() throws {
    root = FileManager.default.temporaryDirectory.appendingPathComponent("folder-\(UUID().uuidString)")
  }

  override func tearDownWithError() throws { try? FileManager.default.removeItem(at: root) }

  private func pair() throws -> (Device, Device) { (try Device("phone", root), try Device("pad", root)) }

  /// Makes the next edit on the other device later on the wall clock.
  private func tick() { Thread.sleep(forTimeInterval: 0.005) }

  private func settle(_ devices: Device...) throws {
    for _ in 0..<3 { for device in devices { try device.sync() } }
    for device in devices {
      XCTAssertFalse(try device.sync().changedAnything, "\(device.name) did not settle")
    }
  }

  private func url(_ kind: String, _ id: String, _ device: String) -> URL {
    root.appendingPathComponent("v1/\(kind)/\(id)/\(device).json")
  }

  private func folderText() throws -> String {
    let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
    return try files.filter { $0.pathExtension == "json" }.map { try String(contentsOf: $0, encoding: .utf8) }.joined()
  }

  // MARK: Everyday use

  func testUnsavedChatReachesTheOtherDeviceAndContinuesThere() throws {
    let (phone, pad) = try pair()
    try phone.store.save(Draft(id: "d", prompt: "a moon", turns: [Turn(id: "1", reply: "ok")]))
    try settle(phone, pad)
    var chat = try XCTUnwrap(pad.draft())
    XCTAssertEqual(chat.turns.map(\.id), ["1"])
    chat.turns.append(Turn(id: "2", reply: "bigger"))
    try pad.store.save(chat)
    try settle(pad, phone)
    XCTAssertEqual(try phone.draft()?.turns.map(\.id), ["1", "2"])
    XCTAssertEqual(try phone.store.fetchAll(Draft.self).count, 1)
  }

  func testWidgetArrivesWithItsVersionsAndSavingDropsTheDraftEverywhere() throws {
    let (phone, pad) = try pair()
    try phone.store.save(Draft(id: "w", prompt: "x"))
    try settle(phone, pad)
    var batch = RecordBatch()
    try batch.save(Widget(id: "w", chat: [Turn(id: "1", reply: "ok")]))
    try batch.save(Version(id: "v1", widgetId: "w", createdAt: 1))
    batch.delete(Draft.self, id: "w")
    try pad.store.commit(batch)
    try settle(pad, phone)
    XCTAssertEqual(try phone.widget("w")?.chat?.count, 1)
    XCTAssertEqual(try phone.store.fetchAll(Version.self).map(\.id), ["v1"])
    XCTAssertNil(try phone.draft("w"))
  }

  func testOnlyTheNewestVersionsTravelAndNoneAreRemoved() throws {
    let (phone, pad) = try pair()
    try phone.store.save(Widget(id: "w"))
    for number in 1...5 { try phone.store.save(Version(id: "v\(number)", widgetId: "w", createdAt: Double(number))) }
    try settle(phone, pad)
    XCTAssertEqual(try pad.store.fetchAll(Version.self).map(\.id).sorted(), ["v3", "v4", "v5"])
    XCTAssertEqual(try phone.store.fetchAll(Version.self).count, 5)
  }

  func testWidgetWithoutAChatStaysReadable() throws {
    let (phone, pad) = try pair()
    try phone.store.save(Widget(id: "w", chat: nil))
    try settle(phone, pad)
    XCTAssertEqual(try pad.widget(), Widget(id: "w", chat: nil))
  }

  func testNothingChangedWritesNothing() throws {
    let (phone, pad) = try pair()
    try phone.store.save(Widget(id: "w"))
    try settle(phone, pad)
    let before = try FileManager.default.attributesOfItem(atPath: url(Widget.kind, "w", "phone").path)[.modificationDate] as? Date
    tick()
    try settle(phone, pad)
    let after = try FileManager.default.attributesOfItem(atPath: url(Widget.kind, "w", "phone").path)[.modificationDate] as? Date
    XCTAssertEqual(before, after)
    XCTAssertFalse(FileManager.default.fileExists(atPath: url(Widget.kind, "w", "pad").path))
  }

  // MARK: Offline and conflicts

  func testBothDevicesEditOfflineAndNoTurnIsLost() throws {
    let (phone, pad) = try pair()
    try phone.store.save(Widget(id: "w", chat: [Turn(id: "1", reply: "a")]))
    try settle(phone, pad)
    try phone.store.save(Widget(id: "w", design: "phone", chat: [Turn(id: "1", reply: "a"), Turn(id: "p", reply: "b")]))
    try phone.store.save(Version(id: "vp", widgetId: "w", createdAt: 1))
    tick()
    try pad.store.save(Widget(id: "w", design: "pad", chat: [Turn(id: "1", reply: "a"), Turn(id: "i", reply: "c")]))
    try pad.store.save(Version(id: "vi", widgetId: "w", createdAt: 2))
    try settle(phone, pad)
    XCTAssertEqual(try phone.widget(), try pad.widget())
    XCTAssertEqual(try phone.widget()?.design, "pad")
    XCTAssertEqual(try phone.widget()?.chat?.map(\.id), ["1", "p", "i"])
    XCTAssertEqual(try pad.store.fetchAll(Version.self).map(\.id).sorted(), ["vi", "vp"])
  }

  func testThreeDevicesAgreeWhateverTheOrder() throws {
    for order in [[0, 1, 2], [2, 1, 0], [1, 2, 0]] {
      try? FileManager.default.removeItem(at: root)
      let devices = try ["a", "b", "c"].map { try Device($0, root) }
      try devices[0].store.save(Widget(id: "w", chat: []))
      for device in devices { try device.sync() }
      for (index, device) in devices.enumerated() {
        try device.store.save(Widget(id: "w", design: "\(index)", chat: [Turn(id: "\(index)", reply: "r")]))
        tick()
      }
      for _ in 0..<4 { for index in order { try devices[index].sync() } }
      let results = try devices.map { try $0.widget() }
      XCTAssertEqual(results[0], results[1])
      XCTAssertEqual(results[1], results[2])
      XCTAssertEqual(results[0]?.design, "2")
      XCTAssertEqual(Set(results[0]?.chat?.map(\.id) ?? []), ["0", "1", "2"])
    }
  }

  /// A phone whose clock runs slow must still be able to change something.
  func testALaterEditWinsEvenWithASlowClock() throws {
    let (phone, pad) = try pair()
    try pad.store.save(Widget(id: "w", design: "old"))
    try pad.store.db.write { try $0.execute(sql: "UPDATE records SET client_updated_at = client_updated_at + 86400000") }
    try settle(pad, phone)
    try phone.store.save(Widget(id: "w", design: "new"))
    try settle(phone, pad)
    XCTAssertEqual(try pad.widget()?.design, "new")
  }

  // MARK: Deletion

  func testDeletedWidgetDoesNotComeBackAndLeavesNoContent() throws {
    let (phone, pad) = try pair()
    let old = try Device("old", root)
    try phone.store.save(Widget(id: "w", name: "private name", chat: [Turn(id: "1", reply: "private reply")]))
    try phone.store.save(Version(id: "v", widgetId: "w", createdAt: 1))
    try settle(phone, pad, old)
    try phone.store.delete(Widget.self, id: "w", alongside: Version.self, ids: ["v"])
    try settle(phone, pad)
    XCTAssertNil(try pad.widget())
    XCTAssertTrue(try pad.store.fetchAll(Version.self).isEmpty)
    XCTAssertFalse(try folderText().contains("private"))
    // Was switched off for a year.
    try settle(old, phone, pad)
    XCTAssertNil(try old.widget())
    XCTAssertNil(try phone.widget())
  }

  func testDeletionWinsOverACopyThatMissedIt() throws {
    let (phone, pad) = try pair()
    try phone.store.save(Widget(id: "w"))
    try settle(phone, pad)
    let stale = try Data(contentsOf: url(Widget.kind, "w", "phone"))
    try pad.store.delete(Widget.self, id: "w")
    try settle(pad, phone)
    try stale.write(to: url(Widget.kind, "w", "phone"))
    try settle(phone, pad)
    XCTAssertNil(try phone.widget())
    XCTAssertNil(try pad.widget())
  }

  func testEditMadeWhileTheOtherDeviceDeletedIsKept() throws {
    for deletesFirst in [true, false] {
      try? FileManager.default.removeItem(at: root)
      let (phone, pad) = try pair()
      try phone.store.save(Draft(id: "d", prompt: "one"))
      try settle(phone, pad)
      if deletesFirst { try phone.store.delete(Draft.self, id: "d") }
      tick()
      try pad.store.save(Draft(id: "d", prompt: "one and more"))
      tick()
      if !deletesFirst { try phone.store.delete(Draft.self, id: "d") }
      try settle(phone, pad)
      XCTAssertEqual(try phone.draft()?.prompt, "one and more")
      XCTAssertEqual(try pad.draft()?.prompt, "one and more")
    }
  }

  func testDraftDiscardedBeforeItEverLeftIsNotAnnounced() throws {
    let (phone, _) = try pair()
    try phone.store.save(Draft(id: "d"))
    try phone.store.delete(Draft.self, id: "d")
    try phone.sync()
    XCTAssertFalse(FileManager.default.fileExists(atPath: url(Draft.kind, "d", "phone").path))
  }

  // MARK: A folder that is not all there

  func testAnEmptiedFolderIsFilledAgainAndDeletesNothing() throws {
    let (phone, pad) = try pair()
    try phone.store.save(Widget(id: "w"))
    try settle(phone, pad)
    try FileManager.default.removeItem(at: root)
    try settle(pad, phone)
    XCTAssertNotNil(try phone.widget())
    XCTAssertNotNil(try pad.widget())
    let new = try Device("new", root)
    try new.sync()
    XCTAssertNotNil(try new.widget())
  }

  func testRecordStillDownloadingWaitsAndIsAskedFor() throws {
    let (phone, pad) = try pair()
    try phone.store.save(Widget(id: "w"))
    try phone.sync()
    pad.remote.hide("phone.json")
    let report = try pad.sync()
    XCTAssertEqual(report.waiting, 1)
    XCTAssertNil(try pad.widget())
    XCTAssertEqual(pad.remote.requests, ["phone.json"])
    pad.remote.showAll()
    try pad.sync()
    XCTAssertNotNil(try pad.widget())
  }

  func testPhotoStillDownloadingDoesNotHoldUpTheWidget() throws {
    let (phone, pad) = try pair()
    phone.photos["pic"] = Data([1, 2, 3])
    try phone.store.save(Widget(id: "w", photo: "pic"))
    try phone.sync()
    pad.remote.hide("pic.jpg")
    XCTAssertEqual(try pad.sync().waitingPhotos, 1)
    XCTAssertNotNil(try pad.widget())
    XCTAssertNil(pad.photos["pic"])
    pad.remote.showAll()
    XCTAssertEqual(try pad.sync().newPhotos, 1)
    XCTAssertEqual(pad.photos["pic"], Data([1, 2, 3]))
  }

  func testChangesToAWidgetWaitForTheWidget() throws {
    let (phone, pad) = try pair()
    try phone.store.save(Widget(id: "w"))
    try phone.store.save(Draft(id: "d", widgetID: "w"))
    try phone.sync()
    pad.remote.hide("/savedWidgets/")
    try pad.sync()
    XCTAssertNil(try pad.draft(), "Without its widget it would turn into a new one.")
    pad.remote.showAll()
    try pad.sync()
    XCTAssertEqual(try pad.draft()?.widgetID, "w")
  }

  func testChangesToADeletedWidgetStillArrive() throws {
    let (phone, pad) = try pair()
    try phone.store.save(Widget(id: "w"))
    try phone.sync()
    try phone.store.delete(Widget.self, id: "w")
    try phone.store.save(Draft(id: "d", widgetID: "w"))
    try phone.sync()
    try pad.sync()
    XCTAssertNotNil(try pad.draft())
  }

  func testDamagedAndNewerFilesAreSkippedAndKept() throws {
    let (phone, pad) = try pair()
    for id in ["good", "torn", "newer", "other"] { try phone.store.save(Widget(id: id)) }
    try phone.sync()
    try Data("{\"format\":1".utf8).write(to: url(Widget.kind, "torn", "phone"))
    try Data("{\"format\":99}".utf8).write(to: url(Widget.kind, "newer", "phone"))
    // A valid file under the wrong name must not become another widget.
    try Data(contentsOf: url(Widget.kind, "good", "phone")).write(to: url(Widget.kind, "other", "phone"))
    let report = try pad.sync()
    XCTAssertEqual(report.skipped, ["torn", "newer", "other"])
    XCTAssertEqual(try pad.store.fetchAll(Widget.self).map(\.id), ["good"])
    XCTAssertEqual(try String(contentsOf: url(Widget.kind, "newer", "phone"), encoding: .utf8), "{\"format\":99}")
    // The device that wrote the damaged file repairs it.
    try phone.sync()
    try pad.sync()
    XCTAssertNotNil(try pad.widget("torn"))
  }

  func testAFileFromANewerSillIsNeverWrittenOver() throws {
    let (phone, _) = try pair()
    try phone.store.save(Widget(id: "w"))
    try phone.sync()
    let newer = Data("{\"format\":99}".utf8)
    try newer.write(to: url(Widget.kind, "w", "phone"))
    try phone.store.save(Widget(id: "w", design: "edit"))
    try phone.sync()
    XCTAssertEqual(try Data(contentsOf: url(Widget.kind, "w", "phone")), newer)
  }

  // MARK: Interruptions

  func testStoppingBetweenTheStoreAndTheFileIsRepaired() throws {
    let (phone, pad) = try pair()
    try phone.store.save(Widget(id: "w", design: "kept"))
    try phone.sync()
    // As if Sill stopped right before writing the file.
    try FileManager.default.removeItem(at: url(Widget.kind, "w", "phone"))
    try phone.sync()
    try pad.sync()
    XCTAssertEqual(try pad.widget()?.design, "kept")
  }

  func testAnEditDuringAPassIsNotOverwritten() throws {
    let (phone, _) = try pair()
    try phone.store.save(Widget(id: "w", design: "typed since"))
    let remote = FolderRecord(
      kind: Widget.kind, id: "w", device: "pad", edits: ["pad": 1], updatedAt: 9,
      payload: .object(["id": .string("w")])
    )
    XCTAssertNil(try phone.store.settle(
      kind: Widget.kind, owner: phone.store.ownerId, id: "w", expectedClock: 1,
      content: remote, edits: remote.edits, relatedKind: nil
    ))
    XCTAssertEqual(try phone.widget()?.design, "typed since")
  }

  /// The other way round: sync wrote after the app read, before the app wrote.
  func testAnAppWriteSeesWhatSyncJustStored() throws {
    let (phone, pad) = try pair()
    try phone.store.save(Draft(id: "d", turns: [Turn(id: "1", reply: "a")]))
    try settle(phone, pad)
    let onScreen = try XCTUnwrap(phone.draft())
    try pad.store.save(Draft(id: "d", turns: onScreen.turns + [Turn(id: "2", reply: "b")]))
    try settle(pad, phone)
    try phone.store.commit { stored in
      var next = onScreen
      next.turns.append(Turn(id: "3", reply: "c"))
      let now = try stored.record(Draft.self, id: "d")
      next.turns = FolderKind.mergeHistory(older: now?.turns ?? [], newer: next.turns)
      var batch = RecordBatch()
      try batch.save(next)
      return batch
    }
    try settle(phone, pad)
    XCTAssertEqual(try pad.draft()?.turns.map(\.id), ["1", "2", "3"])
  }

  func testWhatOnlyMattersOnOneDeviceIsDroppedOnArrivalToo() throws {
    let (_, pad) = try pair()
    let copy = FolderRecord(
      kind: Draft.kind, id: "d", device: "phone", edits: ["phone": 1], updatedAt: 9,
      payload: try AnyJSON(encoding: Draft(id: "d", reservation: "theirs"))
    )
    let file = url(Draft.kind, "d", "phone")
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try JSONEncoder().encode(copy).write(to: file)
    try pad.sync()
    XCTAssertNotNil(try pad.draft())
    XCTAssertNil(try pad.draft()?.reservation)
  }

  func testAReinstalledDeviceWithTheSameNameGetsEverythingBack() throws {
    let (phone, pad) = try pair()
    try phone.store.save(Widget(id: "w", design: "1"))
    try phone.store.save(Widget(id: "w", design: "2"))
    try settle(phone, pad)
    let again = try Device("phone", root)
    try again.sync()
    XCTAssertEqual(try again.widget()?.design, "2")
    try again.store.save(Widget(id: "w", design: "3"))
    try settle(again, pad)
    XCTAssertEqual(try pad.widget()?.design, "3")
  }

  // MARK: What stays on the device

  func testABuildInProgressStaysHereUntilItEnds() throws {
    let (phone, pad) = try pair()
    try phone.store.save(Draft(id: "d", isBuilding: true, reservation: "held"))
    try phone.sync()
    try pad.sync()
    XCTAssertNil(try pad.draft())
    try phone.store.save(Draft(id: "d", turns: [Turn(id: "1", reply: "done")], reservation: "held"))
    try settle(phone, pad)
    XCTAssertEqual(try pad.draft()?.turns.count, 1)
    XCTAssertNil(try pad.draft()?.reservation)
    XCTAssertFalse(try folderText().contains("held"))
    // The other device's reply must not take this device's reservation away.
    try pad.store.save(Draft(id: "d", prompt: "next", turns: [Turn(id: "1", reply: "done")]))
    try settle(pad, phone)
    XCTAssertEqual(try phone.draft()?.prompt, "next")
    XCTAssertEqual(try phone.draft()?.reservation, "held")
  }

  func testKeysInAddressesNeverLeaveAndSurviveEditsElsewhere() throws {
    let (phone, pad) = try pair()
    let linkID = String(repeating: "aB3_", count: 8)
    let address = "https://sill.example/widget-source/\(linkID)"
    let keyed = "https://api.example.com/v1?city=Oslo&api_key=s3cretvalue"
    try phone.store.save(Widget(
      id: "w", design: address, chat: [Turn(id: "1", reply: keyed), Turn(id: "2", reply: "The key \(linkID) works.")]
    ))
    let original = try phone.widget()
    try settle(phone, pad)
    XCTAssertEqual(try phone.widget(), original)
    let folder = try folderText()
    XCTAssertFalse(folder.contains(linkID))
    XCTAssertFalse(folder.contains("s3cretvalue"))
    XCTAssertTrue(folder.contains("city=Oslo"))
    var there = try XCTUnwrap(pad.widget())
    XCTAssertTrue(LinkSecrets.needsReconnect(there.design))
    there.name = "Renamed"
    try pad.store.save(there)
    try settle(pad, phone)
    XCTAssertEqual(try phone.widget()?.name, "Renamed")
    XCTAssertEqual(try phone.widget()?.design, address)
    XCTAssertEqual(try phone.widget()?.chat, original?.chat)
  }

  /// Short keys, keys that look like something else in the record, and keys
  /// with a slash, in an address of a design that is JSON kept as text.
  func testAnyKeyInAnAddressIsHiddenWithoutHarmingTheRecord() throws {
    let values = ["123456", "payload", "abc", "1", "ab/cd/ef", "ab%2Fcd+e=", "https://x.example/a"]
    // Keep cases side by side so paths stay short and teardown removes every case.
    let testRoot = root
    defer { root = testRoot }
    for (escapesSlashes, value) in values.flatMap({ [(false, $0), (true, $0)] }) {
      root = testRoot.appendingPathComponent(UUID().uuidString)
      let (phone, pad) = try pair()
      let address = "https://api.example.com/v1?token=\(value)&city=Oslo#key=\(value)"
      let text = escapesSlashes ? address.replacingOccurrences(of: "/", with: "\\/") : address
      let design = #"{ "id":"w", "url" : "\#(text)", "token":123456, "payload":[1.50, "payload"], "name":"caf\u00e9" }"#
      try phone.store.save(Widget(id: "w", design: design))
      try phone.store.save(Version(id: "v", widgetId: "w", createdAt: 1_123_456))
      try settle(phone, pad)

      let folder = try folderText().replacingOccurrences(of: "\\", with: "")
      XCTAssertFalse(folder.contains("token=\(value)&"), value)
      XCTAssertFalse(folder.contains("key=\(value)"), value)
      XCTAssertEqual(try phone.widget()?.design, design, "Nothing changes on the device that has the key.")
      let there = try XCTUnwrap(pad.widget()?.design)
      XCTAssertTrue(LinkSecrets.needsReconnect(there))
      XCTAssertTrue(there.contains(#""token":123456, "payload":[1.50, "payload"], "name":"caf\u00e9" }"#), "The rest stays the same to the byte.")
      XCTAssertEqual(try pad.store.fetchAll(Version.self).first?.createdAt, 1_123_456)

      // The other device changes the design. The key comes back into the new one.
      try pad.store.save(Widget(id: "w", design: there.replacingOccurrences(of: "Oslo", with: "Rome")))
      try settle(pad, phone)
      XCTAssertEqual(try phone.widget()?.design, design.replacingOccurrences(of: "Oslo", with: "Rome"))
    }
  }

  func testAPasswordInAnAddressIsHidden() throws {
    let (phone, pad) = try pair()
    let address = "https://me:pw1@api.example.com/v1?q=me:pw1"
    try phone.store.save(Widget(id: "w", design: address))
    try settle(phone, pad)
    XCTAssertFalse(try folderText().contains("me:pw1@"))
    XCTAssertEqual(try phone.widget()?.design, address)
  }

  /// The stand-in says where a key belongs, not what it is.
  func testAShortKeyCannotBeGuessedAndEachDeviceKeepsItsOwn() throws {
    let (phone, pad) = try pair()
    func address(_ key: String) -> String { "https://api.example.com/v1?key=\(key)" }
    try phone.store.save(Widget(id: "w", design: address("1111")))
    try settle(phone, pad)
    let hidden = try XCTUnwrap(pad.widget()?.design)
    try pad.store.save(Widget(id: "w", design: address("2222")))
    try settle(pad, phone)
    XCTAssertEqual(try phone.widget()?.design, address("1111"))
    XCTAssertEqual(try pad.widget()?.design, address("2222"))
    XCTAssertTrue(try folderText().contains(hidden.suffix(24)), "Another key, the same stand-in.")
  }

  /// The other device moves a stand-in to where the key was never meant to go.
  /// The device that has the key must not follow.
  func testAKeyNeverComesBackIntoAnotherAddress() throws {
    let linkID = String(repeating: "aB3_", count: 8)
    let link = "https://sill.example/widget-source/\(linkID)"
    let keyed = "https://api.example.com/v1?city=Oslo&key=k1/2"
    let login = "https://me:pw1@api.example.com/v1"
    let moves: [(String, String, String)] = [
      (link, "sill.example", "evil.example"), (link, "https:", "http:"), (link, "/widget-source/", "/source/"),
      (link, "sill.example", "sill.example/other"), (link, "sill.example", "sill.example@evil.example"),
      (link, "https://", "https://evil.example/https://"), (link, "https://", "See https://"),
      (keyed, "api.example.com", "evil.example"), (keyed, "/v1", "/v2"), (keyed, "https:", "http:"),
      (keyed, "&key=", "&token="), (keyed, "&key=", "#key="), (keyed, "api.example.com", "api.example.com:81"),
      (keyed, "https://", "https://evil.example/?u=https://"), (keyed, "https://", "https://evil.example/'https://"),
      (keyed, "https://", #"https://evil.example\\@"#), (keyed, "https://", "Look at https://"),
      (login, "api.example.com", "evil.example"), (login, "me:", "you:"), (login, "/v1", "/v2"),
    ]
    // Keep cases side by side so paths stay short and teardown removes every case.
    let testRoot = root
    defer { root = testRoot }
    for (address, old, new) in moves {
      for isNested in [false, true] {
        root = testRoot.appendingPathComponent(UUID().uuidString)
        let (phone, pad) = try pair()
        func design(_ address: String) -> String { isNested ? #"{"web":{"url":"\#(address)"},"text":"Hi"}"# : address }
        try phone.store.save(Widget(id: "w", design: design(address)))
        try settle(phone, pad)
        let there = try XCTUnwrap(pad.widget()?.design)
        let moved = there.replacingOccurrences(of: old, with: new)
        XCTAssertNotEqual(there, moved)
        try pad.store.save(Widget(id: "w", design: moved))
        try settle(pad, phone)
        XCTAssertEqual(try phone.widget()?.design, moved, "\(address), \(old) to \(new)")
        XCTAssertTrue(LinkSecrets.needsReconnect(moved))
        // Moved back to where it belongs, by the same other device.
        try pad.store.save(Widget(id: "w", design: there))
        try settle(pad, phone)
        XCTAssertTrue(LinkSecrets.needsReconnect(try XCTUnwrap(phone.widget()?.design)), "The key is gone here too.")
      }
    }
  }

  func testAMovedStandInIsNotReadable() throws {
    let (phone, pad) = try pair()
    let key = String(repeating: "aB3_", count: 8)
    let design = #"{"url":"https://api.example.com/v1?key=\#(key)","text":"Hi","note":"My key is \#(key)."}"#
    try phone.store.save(Widget(id: "w", design: design))
    try settle(phone, pad)
    let there = try XCTUnwrap(pad.widget()?.design)
    let start = try XCTUnwrap(there.range(of: LinkSecrets.marker)).lowerBound
    let standIn = String(there[start...].prefix(LinkSecrets.marker.count + 24))
    // Into free text, alone and as the whole address, next to an edit of the city.
    for text in [standIn, "Key: \(standIn)", "https://api.example.com/v1?key=\(standIn)"] {
      let edited = there
        .replacingOccurrences(of: #""text":"Hi""#, with: #""text":"\#(text)""#)
        .replacingOccurrences(of: "?key=", with: "?city=Rome&key=")
      try pad.store.save(Widget(id: "w", design: edited))
      try settle(pad, phone)
      let here = try XCTUnwrap(phone.widget()?.design)
      XCTAssertTrue(here.contains(#""url":"https://api.example.com/v1?city=Rome&key=\#(key)""#), "Same place, same key.")
      XCTAssertTrue(here.contains(#""note":"My key is \#(key).""#), "Unchanged text stays.")
      XCTAssertEqual(here.components(separatedBy: key).count, 3, "Nothing in the free text.")
    }
  }

  func testAnAddressThatHadTwoKeysKeepsBoth() throws {
    let (phone, pad) = try pair()
    func address(_ key: String) -> String { "https://api.example.com/v1?key=\(key)" }
    let chat = [Turn(id: "1", reply: address("old")), Turn(id: "2", reply: address("new"))]
    try phone.store.save(Widget(id: "w", design: address("new"), chat: chat))
    try settle(phone, pad)
    var there = try XCTUnwrap(pad.widget())
    there.design = there.design.replacingOccurrences(of: "?", with: "?city=Rome&")
    try pad.store.save(there)
    try settle(pad, phone)
    XCTAssertEqual(try phone.widget()?.chat, chat)
    XCTAssertEqual(try phone.widget()?.design, "https://api.example.com/v1?city=Rome&key=new")
  }

  // MARK: Photos

  func testPhotoIsRemovedWithItsLastWidgetOnly() throws {
    let (phone, pad) = try pair()
    phone.photos["pic"] = Data([1])
    try phone.store.save(Widget(id: "a", photo: "pic"))
    try phone.store.save(Widget(id: "b", photo: "pic"))
    try settle(phone, pad)
    let file = root.appendingPathComponent("v1/assets/pic.jpg")
    try phone.store.delete(Widget.self, id: "a")
    try settle(phone, pad)
    XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
    try phone.store.delete(Widget.self, id: "b")
    try settle(phone, pad)
    XCTAssertTrue(FileManager.default.fileExists(atPath: file.path), "Something on its way may still need it.")
    try pad.sync(daysLater: 29)
    XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
    try pad.sync(daysLater: 31)
    XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
  }

  /// Saving a chat deletes it and stores a widget. The deletion can arrive first.
  func testPhotoSurvivesWhenOnlyTheChatsDeletionArrived() throws {
    let (phone, pad) = try pair()
    phone.photos["pic"] = Data([7])
    try phone.store.save(Draft(id: "w", photo: "pic"))
    try settle(phone, pad)
    // An old photo, so its own age does not protect it.
    let file = root.appendingPathComponent("v1/assets/pic.jpg")
    try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -90 * 86_400)], ofItemAtPath: file.path)
    var batch = RecordBatch()
    try batch.save(Widget(id: "w", photo: "pic"))
    batch.delete(Draft.self, id: "w")
    try phone.store.commit(batch)
    try phone.sync()
    let widget = url(Widget.kind, "w", "phone").deletingLastPathComponent()
    let aside = root.appendingPathComponent("aside")
    try FileManager.default.moveItem(at: widget, to: aside)
    pad.photos["pic"] = nil
    try pad.sync()
    XCTAssertNil(try pad.draft("w"))
    XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
    try FileManager.default.moveItem(at: aside, to: widget)
    try pad.sync()
    XCTAssertEqual(pad.photos["pic"], Data([7]))
    try pad.sync(daysLater: 400)
    XCTAssertTrue(FileManager.default.fileExists(atPath: file.path), "The widget uses it.")
  }

  /// A list in a damaged or old file cannot make a device send or fetch a
  /// photo that the record does not show.
  func testOnlyPhotosTheRecordShowsTravel() throws {
    let (phone, pad) = try pair()
    phone.photos["pic"] = Data([1])
    pad.photos["photo-album"] = Data([2])
    try phone.store.save(Widget(id: "w", photo: "pic"))
    try phone.sync()
    let file = url(Widget.kind, "w", "phone")
    let text = try String(contentsOf: file, encoding: .utf8)
    let damaged = text.replacingOccurrences(of: #""assets":["pic"]"#, with: #""assets":["other","photo-album","..\/x"]"#)
    XCTAssertNotEqual(text, damaged)
    try Data(damaged.utf8).write(to: file)
    let folder = root.appendingPathComponent("v1/assets")
    try Data([3]).write(to: folder.appendingPathComponent("other.jpg"))
    var report = try pad.sync()
    XCTAssertEqual(pad.photos["pic"], Data([1]))
    XCTAssertNil(pad.photos["other"])
    XCTAssertTrue(report.missingPhotos.isEmpty)
    // Also not when the other device edits it and writes its own file.
    try pad.store.save(Widget(id: "w", name: "Renamed", photo: "pic"))
    report = try pad.sync()
    XCTAssertEqual(Set(try FileManager.default.contentsOfDirectory(atPath: folder.path)), ["pic.jpg", "other.jpg"])
    XCTAssertFalse(try String(contentsOf: url(Widget.kind, "w", "pad"), encoding: .utf8).contains("photo-album"))
  }

  func testAPhotoThatIsNowhereIsReported() throws {
    let (phone, pad) = try pair()
    try phone.store.save(Widget(id: "w", photo: "pic"))
    XCTAssertEqual(try phone.sync().missingPhotos, ["pic"])
    XCTAssertEqual(try pad.sync().missingPhotos, ["pic"])
    phone.photos["pic"] = Data([1])
    XCTAssertTrue(try phone.sync().missingPhotos.isEmpty)
    let report = try pad.sync()
    XCTAssertTrue(report.missingPhotos.isEmpty)
    XCTAssertEqual(report.newPhotos, 1)
  }

  func testWorkThatDoesNotFitIsKeptOnceEverywhere() throws {
    let (phone, pad) = try pair()
    phone.photos["p1"] = Data([1])
    pad.photos["p2"] = Data([2])
    try phone.store.save(Draft(id: "d"))
    try settle(phone, pad)
    try phone.store.save(Draft(id: "d", prompt: "phone", photo: "p1"))
    tick()
    try pad.store.save(Draft(id: "d", prompt: "pad", photo: "p2"))
    try settle(phone, pad)
    for device in [phone, pad] {
      XCTAssertEqual(try device.store.fetchAll(Draft.self).map(\.prompt).sorted(), ["pad", "phone"])
      XCTAssertEqual(device.photos["p1"], Data([1]))
      XCTAssertEqual(device.photos["p2"], Data([2]))
    }
    // Discarding the original leaves the other one and its photo.
    try pad.store.delete(Draft.self, id: "d")
    try settle(pad, phone)
    try phone.sync(daysLater: 60)
    XCTAssertTrue(FileManager.default.fileExists(atPath: root.appendingPathComponent("v1/assets/p1.jpg").path))
    // And once discarded, the same old copies do not make it again.
    let extra = try XCTUnwrap(phone.store.fetchAll(Draft.self).first)
    try phone.store.delete(Draft.self, id: extra.id)
    try settle(phone, pad)
    XCTAssertTrue(try pad.store.fetchAll(Draft.self).isEmpty)
    XCTAssertTrue(try phone.store.fetchAll(Draft.self).isEmpty)
  }

  func testStableIDsAreUUIDs() {
    XCTAssertNotNil(UUID(uuidString: FolderKind.stableID("a")))
    XCTAssertEqual(FolderKind.stableID("a"), FolderKind.stableID("a"))
    XCTAssertNotEqual(FolderKind.stableID("a"), FolderKind.stableID("b"))
  }

  func testAPhotoWithoutARecordYetIsLeftAlone() throws {
    let (phone, _) = try pair()
    let file = root.appendingPathComponent("v1/assets/early.jpg")
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data([1]).write(to: file)
    try phone.sync()
    XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
  }

  // MARK: Accounts

  func testAnotherAccountNeverSeesOrSendsTheFirstOnes() throws {
    let (phone, _) = try pair()
    try phone.store.save(Widget(id: "first"))
    try phone.sync()
    try phone.store.setOwner("icloud-2")
    let second = try Device("phone", root.appendingPathComponent("second"), store: phone.store)
    try second.sync()
    XCTAssertTrue(try second.store.fetchAll(Widget.self).isEmpty)
    XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("second/v1/savedWidgets/first").path))
    XCTAssertTrue(try second.store.hasRowsOfOtherOwners())
    try phone.store.setOwner(nil)
    XCTAssertNotNil(try phone.widget("first"))
  }

  func testAPassStopsWhenTheAccountChanges() throws {
    let (phone, pad) = try pair()
    try phone.store.save(Widget(id: "w"))
    try phone.sync()
    XCTAssertThrowsError(try pad.sync(isCurrent: { false })) { XCTAssertTrue($0 is CancellationError) }
    XCTAssertNil(try pad.widget())
  }

  private func signIn(
    _ accounts: inout FolderAccounts, _ account: String, on device: String = "phone", marks: Set<String>? = [], id: String = "x"
  ) -> Bool {
    let token = Data(account.utf8)
    return accounts.signIn(token: token, device: device, marks: marks, isSame: { $0 == token }, newID: { id })
  }

  func testEachAccountKeepsItsOwnPart() {
    var accounts = FolderAccounts()
    XCTAssertFalse(signIn(&accounts, "a", marks: nil), "Nothing is bound until the folder is there.")
    XCTAssertTrue(signIn(&accounts, "a", id: "1"))
    XCTAssertEqual(accounts.activeOwner, LocalStore.localOwner, "Earlier widgets join the first account.")
    XCTAssertTrue(signIn(&accounts, "b", id: "2"))
    XCTAssertEqual(accounts.activeOwner, "icloud-2")
    XCTAssertTrue(signIn(&accounts, "a", marks: nil))
    XCTAssertEqual(accounts.activeOwner, LocalStore.localOwner)
    // Another account while its folder cannot be reached still hides this one.
    XCTAssertTrue(signIn(&accounts, "c", marks: nil, id: "3"))
    XCTAssertEqual(accounts.activeOwner, "icloud-3")
  }

  func testARestoredBackupNeedsProofOfTheAccount() {
    var accounts = FolderAccounts()
    XCTAssertTrue(signIn(&accounts, "a", id: "mark-a"))
    var stranger = accounts
    // The same token bytes mean nothing on another device.
    XCTAssertTrue(signIn(&stranger, "a", on: "new", marks: ["mark-z"], id: "9"))
    XCTAssertEqual(stranger.activeOwner, "icloud-9", "The restored library is not shown or sent.")
    var same = accounts
    XCTAssertTrue(signIn(&same, "new token", on: "new", marks: ["mark-a"]))
    XCTAssertEqual(same.activeOwner, LocalStore.localOwner)
    // The folder's list came later than the first launch.
    var late = accounts
    XCTAssertTrue(signIn(&late, "new token", on: "new", marks: [], id: "9"))
    XCTAssertEqual(late.setAside(marks: ["mark-a"]), [LocalStore.localOwner])
    XCTAssertEqual(late.setAside(marks: ["mark-z"]), [])
  }

  func testAccountsAreStoredWithTheRowsAndDamageStopsSync() throws {
    let store = try LocalStore(path: nil)
    XCTAssertEqual(try store.folderAccounts(), FolderAccounts())
    var accounts = FolderAccounts()
    XCTAssertTrue(signIn(&accounts, "a"))
    try store.saveFolderAccounts(accounts)
    XCTAssertEqual(try store.folderAccounts(), accounts)
    try store.db.write { try $0.execute(sql: "UPDATE folder_accounts SET payload = x'00'") }
    XCTAssertThrowsError(try store.folderAccounts())
  }

  // MARK: Switching while Sill runs

  private func follow(
    _ session: FolderAccountSession, _ account: String, marks: Set<String>? = nil, id: String = "x",
    isArchived: Bool = true, willSwitch: () -> Void = {}
  ) throws -> Bool {
    let token = Data(account.utf8)
    return try session.follow(
      identity: account, token: isArchived ? token : Data(), device: "phone", marks: marks,
      isSame: { isArchived && $0 == token }, newID: { id }, willSwitch: willSwitch
    )
  }

  func testAnotherAccountIsHiddenBeforeItsFolderCanBeRead() throws {
    let store = try LocalStore(path: nil)
    try store.save(Widget(id: "first"))
    let session = try FolderAccountSession(store: store)
    XCTAssertFalse(try follow(session, "a"), "Nothing is bound yet, and Sill works on this device.")
    XCTAssertEqual(try store.fetchAll(Widget.self).count, 1)
    XCTAssertTrue(try follow(session, "a", marks: []))
    var ownerAtSwitch: String?
    XCTAssertTrue(try follow(session, "b", id: "2") { ownerAtSwitch = store.ownerId })
    XCTAssertEqual(ownerAtSwitch, LocalStore.localOwner, "Open chats are still written to their own part.")
    XCTAssertTrue(try store.fetchAll(Widget.self).isEmpty)
    // After a relaunch without any account, the last library is still there.
    XCTAssertEqual(try FolderAccountSession(store: store).accounts?.activeOwner, "icloud-2")
    XCTAssertEqual(store.ownerId, "icloud-2")
  }

  func testAnotherAccountIsHiddenEvenWhenThatCannotBeSaved() throws {
    let store = try LocalStore(path: nil)
    try store.save(Widget(id: "first"))
    let session = try FolderAccountSession(store: store)
    XCTAssertTrue(try follow(session, "a", marks: []))
    try store.db.write {
      try $0.execute(sql: "CREATE TRIGGER full BEFORE INSERT ON folder_accounts BEGIN SELECT RAISE(ABORT, 'full'); END")
    }
    for _ in 0..<2 {
      XCTAssertThrowsError(try follow(session, "b", id: "2"), "Not remembered, so nothing may sync.")
      XCTAssertEqual(store.ownerId, "icloud-2")
      XCTAssertTrue(try store.fetchAll(Widget.self).isEmpty)
    }
    try store.db.write { try $0.execute(sql: "DROP TRIGGER full") }
    XCTAssertTrue(try follow(session, "b"))
    XCTAssertEqual(try store.folderAccounts().activeOwner, "icloud-2")
    XCTAssertTrue(try follow(session, "a"))
    XCTAssertEqual(try store.fetchAll(Widget.self).count, 1)
  }

  /// iCloud's token cannot be stored or read back, so only the live one and
  /// the marks in the folder tell who is signed in.
  func testATokenThatCannotBeStoredDoesNotSwitchOnEveryPass() throws {
    let store = try LocalStore(path: nil)
    try store.save(Widget(id: "first"))
    var switches = 0
    var ids = 0
    func pass(_ session: FolderAccountSession, _ account: String, marks: Set<String>?) throws -> String {
      ids += 1
      XCTAssertTrue(try follow(session, account, marks: marks, id: "\(ids)", isArchived: false) { switches += 1 })
      return store.ownerId
    }
    var session = try FolderAccountSession(store: store)
    XCTAssertFalse(try follow(session, "a", isArchived: false))
    XCTAssertEqual(try pass(session, "a", marks: []), LocalStore.localOwner)
    let mark = try XCTUnwrap(session.accounts?.activeMark)
    for marks in [nil, [mark], nil, [], nil, [mark, "other"]] as [Set<String>?] {
      XCTAssertEqual(try pass(session, "a", marks: marks), LocalStore.localOwner)
    }
    XCTAssertEqual(switches, 0)

    // After a relaunch the folder has to prove it, once.
    session = try FolderAccountSession(store: store)
    let waiting = try pass(session, "a", marks: nil)
    XCTAssertNotEqual(waiting, LocalStore.localOwner, "Not proven yet, so not shown.")
    try store.save(Widget(id: "made while waiting"))
    XCTAssertEqual(try pass(session, "a", marks: nil), waiting)
    XCTAssertEqual(try pass(session, "a", marks: []), waiting)
    for marks in [[mark], nil, [mark]] as [Set<String>?] {
      XCTAssertEqual(try pass(session, "a", marks: marks), LocalStore.localOwner)
    }
    XCTAssertEqual(switches, 2)
    XCTAssertEqual(session.setAside(marks: [mark]), [waiting], "What was made while waiting is still sent.")

    // Another account never gets either part, also not when the first returns.
    let other = try pass(session, "b", marks: nil)
    XCTAssertFalse([LocalStore.localOwner, waiting].contains(other))
    XCTAssertEqual(try pass(session, "b", marks: []), other)
    XCTAssertEqual(session.setAside(marks: []), [])
    XCTAssertNotEqual(try pass(session, "a", marks: nil), other)
    XCTAssertEqual(try pass(session, "a", marks: [mark]), LocalStore.localOwner)
  }

  func testUnreadableAccountsShowNobodysLibrary() throws {
    let store = try LocalStore(path: nil)
    try store.save(Widget(id: "first"))
    XCTAssertTrue(try follow(FolderAccountSession(store: store), "a", marks: []))
    let good = try store.folderAccounts()
    try store.db.write { try $0.execute(sql: "UPDATE folder_accounts SET payload = x'00'") }
    let session = try FolderAccountSession(store: store)
    XCTAssertNil(session.accounts)
    XCTAssertTrue(try store.fetchAll(Widget.self).isEmpty)
    XCTAssertThrowsError(try follow(session, "a"))
    XCTAssertTrue(try store.fetchAll(Widget.self).isEmpty)
    try store.saveFolderAccounts(good)
    XCTAssertTrue(try follow(session, "a"))
    XCTAssertEqual(try store.fetchAll(Widget.self).count, 1)
  }

  func testMarksAreReadBackFromTheFolder() throws {
    let files = FolderFiles(root: root)
    XCTAssertEqual(try files.marks(), [])
    try files.addMark("one")
    try files.addMark("two")
    try files.addMark("one")
    XCTAssertEqual(try files.marks(), ["one", "two"])
    XCTAssertThrowsError(try files.addMark("../out"))
  }

  // MARK: Seeded model

  /// Random edits, deletes and passes on three devices. Afterwards all agree,
  /// every turn of a live chat is there once, and nothing deleted returns.
  func testRandomUseAlwaysConverges() throws {
    for seed in 1...25 {
      try? FileManager.default.removeItem(at: root)
      var random = Seeded(state: UInt64(seed))
      let devices = try ["a", "b", "c"].map { try Device($0, root) }
      var sent: [String: Set<String>] = [:]
      var deletes: Set<String> = []
      for step in 0..<40 {
        let device = devices[Int.random(in: 0..<3, using: &random)]
        let id = "w\(Int.random(in: 0..<3, using: &random))"
        switch Int.random(in: 0..<10, using: &random) {
        case 0..<5:
          // A deleted id is never used again, like a UUID.
          var widget = try device.widget(id)
          if widget == nil {
            guard !deletes.contains(id) else { continue }
            widget = Widget(id: id, chat: [])
          }
          widget?.design = "\(step)"
          widget?.chat?.append(Turn(id: "\(step)", reply: "r"))
          try device.store.save(XCTUnwrap(widget))
          sent[id, default: []].insert("\(step)")
        case 5:
          guard try device.widget(id) != nil else { continue }
          try device.store.delete(Widget.self, id: id)
          deletes.insert(id)
        default:
          try device.sync()
        }
      }
      for _ in 0..<4 { for device in devices { try device.sync() } }
      let states = try devices.map { try $0.store.fetchAll(Widget.self) }
      XCTAssertEqual(states[0], states[1], "seed \(seed)")
      XCTAssertEqual(states[1], states[2], "seed \(seed)")
      for id in ["w0", "w1", "w2"] where !deletes.contains(id) {
        let turns = states[0].first { $0.id == id }?.chat?.map(\.id) ?? []
        XCTAssertEqual(Set(turns), sent[id] ?? [], "seed \(seed)")
        XCTAssertEqual(turns.count, Set(turns).count, "seed \(seed)")
      }
    }
  }
}

private struct Seeded: RandomNumberGenerator {
  var state: UInt64
  mutating func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var z = state
    z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
    z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
    return z ^ (z >> 31)
  }
}
