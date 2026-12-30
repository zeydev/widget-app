import XCTest
@testable import DataKit

private struct Draft: SyncRecord, Equatable {
  static let kind = "chatDrafts"
  let id: String
  var text: String
}

private struct Saved: SyncRecord, Equatable {
  static let kind = "savedWidgets"
  let id: String
  var name: String
}

/// The same table as a later app version would write it.
private struct NewerDraft: SyncRecord {
  static let kind = "chatDrafts"
  let id: String
  let parts: [String]
}

final class RecordChangesTests: XCTestCase {
  private let owner = LocalStore.localOwner

  func testBatchSavesAndDeletesTogetherAndLeavesOtherRowsAlone() throws {
    let store = try LocalStore(path: nil)
    try store.save(Draft(id: "a", text: "private words"))
    try store.save(Draft(id: "b", text: "other chat"))

    var batch = RecordBatch()
    try batch.save(Saved(id: "a", name: "Moon"))
    batch.delete(Draft.self, id: "a")
    batch.delete(Draft.self, id: "never-stored")
    try store.commit(batch)

    XCTAssertEqual(try store.fetchAll(Saved.self), [Saved(id: "a", name: "Moon")])
    XCTAssertEqual(try store.fetchAll(Draft.self), [Draft(id: "b", text: "other chat")])
    let changes = try store.changes(kind: Draft.kind)
    XCTAssertEqual(changes.map(\.id), ["a", "b"])
    XCTAssertNotNil(changes[0].deletedAt)
    XCTAssertNil(changes[0].payload, "A discarded chat must not travel or stay readable.")
  }

  /// A failure halfway must not save the widget and also keep the draft, or lose both.
  func testBatchRollsBackAsAWhole() throws {
    let store = try LocalStore(path: nil)
    try store.save(Draft(id: "a", text: "words"))
    try store.db.write { db in
      try db.execute(sql: """
        CREATE TRIGGER refuse BEFORE UPDATE ON records WHEN NEW.kind = 'chatDrafts'
        BEGIN SELECT RAISE(ABORT, 'disk full'); END
        """)
    }
    var batch = RecordBatch()
    try batch.save(Saved(id: "a", name: "Moon"))
    batch.delete(Draft.self, id: "a")
    XCTAssertThrowsError(try store.commit(batch))
    XCTAssertTrue(try store.fetchAll(Saved.self).isEmpty)
    XCTAssertEqual(try store.fetchAll(Draft.self), [Draft(id: "a", text: "words")])
  }

  func testRowsSurviveReopeningTheFile() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let path = folder.appendingPathComponent("app.sqlite").path
    do {
      let store = try LocalStore(path: path)
      try store.save(Draft(id: "a", text: "one"))
      try store.save(Draft(id: "b", text: "two"))
      var batch = RecordBatch()
      batch.delete(Draft.self, id: "a")
      try store.commit(batch)
    }
    let reopened = try LocalStore(path: path)
    XCTAssertEqual(try reopened.fetchAll(Draft.self), [Draft(id: "b", text: "two")])
    XCTAssertEqual(try reopened.changes(kind: Draft.kind).count, 2)
  }

  func testUnreadableRowIsKeptAndStillTravels() throws {
    let phone = try LocalStore(path: nil)
    let tablet = try LocalStore(path: nil)
    try phone.save(NewerDraft(id: "new", parts: ["x"]))
    try phone.save(Draft(id: "old", text: "words"))
    XCTAssertEqual(try phone.fetchAll(Draft.self).map(\.id), ["old"])
    XCTAssertTrue(try phone.hasQuarantinedRows(kind: Draft.kind))

    try tablet.apply(try phone.changes(kind: Draft.kind), owner: owner)
    XCTAssertEqual(try tablet.fetchAll(NewerDraft.self).map(\.parts), [["x"]])
  }

  func testApplyKeepsTheNewerCopyAndRepeatsSafely() throws {
    let phone = try LocalStore(path: nil)
    let tablet = try LocalStore(path: nil)
    try phone.save(Draft(id: "a", text: "first"))
    let first = try phone.changes(kind: Draft.kind)
    XCTAssertEqual(try tablet.apply(first, owner: owner), first)
    XCTAssertEqual(try tablet.apply(first, owner: owner), [])

    try tablet.save(Draft(id: "a", text: "second"))
    XCTAssertEqual(try tablet.apply(first, owner: owner), [], "An old file must not undo a newer edit.")
    try phone.apply(try tablet.changes(kind: Draft.kind), owner: owner)
    XCTAssertEqual(try phone.fetchAll(Draft.self), [Draft(id: "a", text: "second")])
  }

  func testDeletionIsNotUndoneByAnOlderCopy() throws {
    let phone = try LocalStore(path: nil)
    let tablet = try LocalStore(path: nil)
    try phone.save(Draft(id: "a", text: "words"))
    let old = try phone.changes(kind: Draft.kind)
    try tablet.apply(old, owner: owner)
    var batch = RecordBatch()
    batch.delete(Draft.self, id: "a")
    try phone.commit(batch)

    try phone.apply(old, owner: owner)
    XCTAssertTrue(try phone.fetchAll(Draft.self).isEmpty)
    try tablet.apply(try phone.changes(kind: Draft.kind), owner: owner)
    XCTAssertTrue(try tablet.fetchAll(Draft.self).isEmpty)
  }

  /// No server decides ties, so the order of arrival must not matter.
  func testTiesResolveTheSameWayOnBothDevices() throws {
    let clock: Int64 = 1_000
    let one = RecordChange(kind: "chatDrafts", id: "a", payload: Data(#"{"id":"a","text":"1"}"#.utf8), clock: clock, deletedAt: nil)
    let two = RecordChange(kind: "chatDrafts", id: "a", payload: Data(#"{"id":"a","text":"2"}"#.utf8), clock: clock, deletedAt: nil)
    let gone = RecordChange(kind: "chatDrafts", id: "a", payload: nil, clock: clock, deletedAt: clock)
    for pair in [[one, two], [one, gone], [two, gone]] {
      let forward = try LocalStore(path: nil)
      let backward = try LocalStore(path: nil)
      try forward.apply(pair, owner: owner)
      try backward.apply(pair.reversed(), owner: owner)
      XCTAssertEqual(try forward.changes(kind: "chatDrafts"), try backward.changes(kind: "chatDrafts"))
    }
    XCTAssertFalse(one.replaces(one))
  }

  func testApplyRefusesAnotherOwnerAndBrokenCopies() throws {
    let store = try LocalStore(path: nil)
    let broken = RecordChange(kind: "chatDrafts", id: "a", payload: nil, clock: 5, deletedAt: nil)
    XCTAssertEqual(try store.apply([broken], owner: owner), [])
    let good = RecordChange(kind: "chatDrafts", id: "a", payload: Data(#"{"id":"a","text":"1"}"#.utf8), clock: 5, deletedAt: nil)
    try store.setOwner("other")
    XCTAssertThrowsError(try store.apply([good], owner: owner))
    XCTAssertTrue(try store.changes(kind: "chatDrafts").isEmpty)
  }
}
