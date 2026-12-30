import Foundation
import GRDB
import Supabase

/// A stored row next to what the shared folder last knew about it.
struct FolderRow: Sendable {
  let id: String
  let payload: Data
  let clock: Int64
  let deletedAt: Int64?
  let isUnreadable: Bool
  /// Nil when this row has never been in the folder.
  let edits: EditVector?
  let syncedClock: Int64?

  var hasNewEdits: Bool { edits == nil || syncedClock != clock }
}

extension LocalStore {
  func folderRows(kind: String, owner: String) throws -> [FolderRow] {
    try db.read { db in
      try Row.fetchAll(db, sql: """
        SELECT r.id, r.payload, r.client_updated_at, r.deleted_at, r.quarantined, s.edits, s.synced_clock
        FROM records r LEFT JOIN folder_state s
          ON s.kind = r.kind AND s.owner_id = r.owner_id AND s.id = r.id
        WHERE r.kind = ? AND r.owner_id = ? ORDER BY r.id
        """, arguments: [kind, owner]).map { row in
        let edits: Data? = row["edits"]
        let quarantined: Int = row["quarantined"]
        return FolderRow(
          id: row["id"], payload: row["payload"], clock: row["client_updated_at"],
          deletedAt: row["deleted_at"], isUnreadable: quarantined != 0,
          edits: edits.flatMap { try? JSONDecoder().decode(EditVector.self, from: $0) },
          syncedClock: row["synced_clock"]
        )
      }
    }
  }

  /// Stores what a record and the folder agreed on, in one transaction. Returns
  /// nil, having written nothing, when the row was edited since it was read.
  /// A nil `content` leaves the row as it is and only notes the agreement.
  /// `extras` are added unless a row, even a deleted one, has the id. Returns
  /// the ids that were added.
  func settle(
    kind: String, owner: String, id: String, expectedClock: Int64?,
    content: FolderRecord?, edits: EditVector, relatedKind: String?, extras: [String: AnyJSON] = [:]
  ) throws -> Set<String>? {
    let encoder = JSONEncoder()
    return try db.write { db in
      let clock = try Int64.fetchOne(
        db, sql: "SELECT client_updated_at FROM records WHERE kind = ? AND owner_id = ? AND id = ?",
        arguments: [kind, owner, id]
      )
      guard clock == expectedClock else { return nil }
      var synced = clock ?? 0
      if let content {
        // Never move a row's clock back, or an edit could reuse an old value.
        synced = max(content.updatedAt, (clock ?? 0) + 1)
        try put(
          in: db, kind: kind, owner: owner, id: id,
          payload: try content.payload.map { try encoder.encode($0) }, clock: synced, deletedAt: content.deletedAt
        )
        if let relatedKind {
          for (relatedID, payload) in content.related {
            let isLive = try Bool.fetchOne(db, sql: """
              SELECT EXISTS(SELECT 1 FROM records
              WHERE kind = ? AND owner_id = ? AND id = ? AND deleted_at IS NULL)
              """, arguments: [relatedKind, owner, relatedID]) ?? false
            if isLive { continue }
            try put(
              in: db, kind: relatedKind, owner: owner, id: relatedID,
              payload: try encoder.encode(payload), clock: synced, deletedAt: nil
            )
          }
        }
      }
      try db.execute(sql: """
        INSERT OR REPLACE INTO folder_state (kind, owner_id, id, edits, synced_clock) VALUES (?, ?, ?, ?, ?)
        """, arguments: [kind, owner, id, try encoder.encode(edits), synced])
      var added: Set<String> = []
      for (extraID, payload) in extras {
        let exists = try Bool.fetchOne(db, sql: """
          SELECT EXISTS(SELECT 1 FROM records WHERE kind = ? AND owner_id = ? AND id = ?)
          """, arguments: [kind, owner, extraID]) ?? false
        if exists { continue }
        try put(
          in: db, kind: kind, owner: owner, id: extraID,
          payload: try encoder.encode(payload), clock: SyncRules.nowMs(), deletedAt: nil
        )
        added.insert(extraID)
      }
      return added
    }
  }

  /// Rows of `kind` go with their deleted parent and keep no content.
  func deleteRelated(kind: String, owner: String, ids: [String]) throws {
    try db.write { db in
      for id in ids {
        try write(in: db, owner: owner, kind: kind, id: id, payload: Data("{}".utf8), deleted: true)
      }
    }
  }

  private func put(
    in db: Database, kind: String, owner: String, id: String, payload: Data?, clock: Int64, deletedAt: Int64?
  ) throws {
    try db.execute(sql: """
      INSERT OR REPLACE INTO records (kind, id, owner_id, payload, client_updated_at, deleted_at, dirty, quarantined)
      VALUES (?, ?, ?, ?, ?, ?, 1, 0)
      """, arguments: [kind, id, owner, payload ?? Data("{}".utf8), clock, deletedAt])
  }
}
