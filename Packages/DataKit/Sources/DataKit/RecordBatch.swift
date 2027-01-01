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

/// What is stored right now, inside the transaction that is about to write.
public struct RecordReader {
  let db: Database
  let owner: String

  /// Throws for a row this build cannot read, so it is never written over.
  public func record<T: SyncRecord>(_ type: T.Type, id: String) throws -> T? {
    let data = try Data.fetchOne(db, sql: """
      SELECT payload FROM records WHERE kind = ? AND owner_id = ? AND id = ? AND deleted_at IS NULL
      """, arguments: [T.kind, owner, id])
    return try data.map { try JSONDecoder().decode(type, from: $0) }
  }

  /// True for a deleted row too.
  public func hasRow<T: SyncRecord>(_ type: T.Type, id: String) throws -> Bool {
    try Bool.fetchOne(db, sql: """
      SELECT EXISTS(SELECT 1 FROM records WHERE kind = ? AND owner_id = ? AND id = ?)
      """, arguments: [T.kind, owner, id]) ?? false
  }
}

extension LocalStore {
  public func commit(_ batch: RecordBatch) throws {
    try commit(reading: { _ in batch })
  }

  /// Decides what to write from what is stored, with nothing able to change in
  /// between. Use it for any write that must not undo what sync just brought in.
  public func commit(reading make: (RecordReader) throws -> RecordBatch) throws {
    let emptyPayload = Data("{}".utf8)
    try db.write { db in
      let owner = ownerId
      for operation in try make(RecordReader(db: db, owner: owner)).operations {
        switch operation {
        case let .save(kind, id, payload):
          try write(in: db, owner: owner, kind: kind, id: id, payload: payload, deleted: false)
        case let .delete(kind, id):
          try write(in: db, owner: owner, kind: kind, id: id, payload: emptyPayload, deleted: true)
        }
      }
    }
  }
}
