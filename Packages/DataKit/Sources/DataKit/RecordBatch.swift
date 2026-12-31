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
}
