import Foundation
import GRDB

/// Several writes that succeed or fail together, for any mix of record kinds.
public struct RecordBatch: Sendable {
  enum Operation: Sendable {
    case save(kind: String, id: String, payload: Data)
    case delete(kind: String, id: String)
  }

  var operations: [Operation] = []

  public init() {}

  public mutating func save<T: SyncRecord>(_ record: T) throws {
    operations.append(.save(kind: T.kind, id: record.id, payload: try JSONEncoder().encode(record)))
  }

  /// Leaves a tombstone and drops the payload. A row that never existed stays absent.
  public mutating func delete<T: SyncRecord>(_ type: T.Type, id: String) {
    operations.append(.delete(kind: T.kind, id: id))
  }
}

/// One stored row as another device needs to see it: a live payload or a deletion,
/// with the edit clock that decides which copy is newer. Transport neutral.
public struct RecordChange: Codable, Equatable, Sendable {
  public let kind: String
  public let id: String
  /// The record's JSON, byte for byte. Nil for a deletion.
  public let payload: Data?
  /// Edit clock in epoch ms, from `SyncRules.nextEditClock`.
  public let clock: Int64
  /// Epoch ms. Nil while the record is live.
  public let deletedAt: Int64?

  public init(kind: String, id: String, payload: Data?, clock: Int64, deletedAt: Int64?) {
    self.kind = kind
    self.id = id
    self.payload = deletedAt == nil ? payload : nil
    self.clock = clock
    self.deletedAt = deletedAt
  }

  /// Whether this copy replaces `other` on every device, whichever arrives first.
  /// The newer clock wins. On a tie a deletion wins, then the greater payload, so
  /// two devices without a server between them still end up with the same row.
  public func replaces(_ other: RecordChange) -> Bool {
    if clock != other.clock { return clock > other.clock }
    if (deletedAt != nil) != (other.deletedAt != nil) { return deletedAt != nil }
    return (other.payload ?? Data()).lexicographicallyPrecedes(payload ?? Data())
  }
}

extension LocalStore {
  public func commit(_ batch: RecordBatch) throws {
    let emptyPayload = Data("{}".utf8)
    try db.write { db in
      let owner = ownerId
      for operation in batch.operations {
        switch operation {
        case let .save(kind, id, payload):
          try write(in: db, owner: owner, kind: kind, id: id, payload: payload, deleted: false)
        case let .delete(kind, id):
          try write(in: db, owner: owner, kind: kind, id: id, payload: emptyPayload, deleted: true)
        }
      }
    }
  }

  /// Every row of one kind for the current owner, deletions included. Rows this
  /// build cannot read are included too, because a newer build may have written them.
  public func changes(kind: String) throws -> [RecordChange] {
    let owner = ownerId
    return try db.read { db in
      try Row.fetchAll(db, sql: """
        SELECT id, payload, client_updated_at, deleted_at FROM records
        WHERE kind = ? AND owner_id = ? ORDER BY id
        """, arguments: [kind, owner]).map { Self.change(kind: kind, row: $0) }
    }
  }

  /// Merges copies from another device in one transaction and returns the ones that
  /// replaced a local row. Applying the same change twice does nothing. `owner` is the
  /// owner the changes were read for; after a switch the call throws and writes nothing.
  @discardableResult
  public func apply(_ changes: [RecordChange], owner: String) throws -> [RecordChange] {
    try db.write { db in
      guard owner == ownerId else { throw CancellationError() }
      var applied: [RecordChange] = []
      for change in changes {
        // A live row without a payload is a broken copy, never an empty record.
        guard change.deletedAt != nil || change.payload != nil else { continue }
        let row = try Row.fetchOne(db, sql: """
          SELECT id, payload, client_updated_at, deleted_at FROM records
          WHERE kind = ? AND owner_id = ? AND id = ?
          """, arguments: [change.kind, owner, change.id])
        if let row, !change.replaces(Self.change(kind: change.kind, row: row)) { continue }
        try db.execute(sql: """
          INSERT OR REPLACE INTO records (kind, id, owner_id, payload, client_updated_at, deleted_at, dirty, quarantined)
          VALUES (?, ?, ?, ?, ?, ?, 0, 0)
          """, arguments: [
            change.kind, change.id, owner, change.payload ?? Data("{}".utf8), change.clock, change.deletedAt,
          ])
        applied.append(change)
      }
      return applied
    }
  }

  private static func change(kind: String, row: Row) -> RecordChange {
    RecordChange(
      kind: kind, id: row["id"], payload: row["payload"],
      clock: row["client_updated_at"], deletedAt: row["deleted_at"]
    )
  }
}
