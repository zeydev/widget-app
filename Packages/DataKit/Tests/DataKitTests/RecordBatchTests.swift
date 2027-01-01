import GRDB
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

final class RecordBatchTests: XCTestCase {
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
    let gone = try store.db.read { db in
      try Row.fetchAll(db, sql: "SELECT id, payload FROM records WHERE kind = 'chatDrafts' AND deleted_at IS NOT NULL")
    }
    XCTAssertEqual(gone.map { $0["id"] as String }, ["a"], "A row that never existed stays absent.")
    XCTAssertEqual(gone.map { $0["payload"] as Data }, [Data("{}".utf8)], "A discarded chat must not stay readable.")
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
  }

  /// A chat written by a newer app is hidden, not lost, when others change.
  func testBatchKeepsUnreadableRows() throws {
    let store = try LocalStore(path: nil)
    try store.save(NewerDraft(id: "new", parts: ["x"]))
    try store.save(Draft(id: "old", text: "words"))
    XCTAssertEqual(try store.fetchAll(Draft.self).map(\.id), ["old"])
    XCTAssertTrue(try store.hasQuarantinedRows(kind: Draft.kind))

    var batch = RecordBatch()
    batch.delete(Draft.self, id: "old")
    try store.commit(batch)
    XCTAssertEqual(try store.fetchAll(NewerDraft.self).map(\.parts), [["x"]])
  }
}
