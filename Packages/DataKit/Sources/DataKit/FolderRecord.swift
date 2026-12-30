import Foundation
import Supabase

/// Which edits a copy of a record has seen: device id to that device's edit count.
/// It tells "newer" apart from "edited at the same time", which a wall clock cannot.
public typealias EditVector = [String: Int64]

/// A record's JSON while it is being merged.
public typealias FolderPayload = AnyJSON

extension FolderPayload {
  public init<T: Encodable>(encoding value: T) throws {
    self = try JSONDecoder().decode(AnyJSON.self, from: JSONEncoder().encode(value))
  }

  public func decoded<T: Decodable>(_ type: T.Type) throws -> T {
    try JSONDecoder().decode(type, from: JSONEncoder().encode(self))
  }
}

/// One device's copy of one record, as it sits in the shared folder at
/// `v1/<kind>/<id>/<device>.json`. Only that device ever writes the file, so the
/// file provider never has two writers to reconcile. See the DataKit README.
struct FolderRecord: Codable, Equatable, Sendable {
  static let currentFormat = 1

  var format = FolderRecord.currentFormat
  var kind: String
  var id: String
  var device: String
  var edits: EditVector
  /// Epoch ms of the last edit. It only orders edits made at the same time.
  var updatedAt: Int64
  var deletedAt: Int64?
  /// Nil once deleted, so a tombstone keeps nothing the user wrote.
  var payload: AnyJSON?
  /// Append-only rows that belong to this record, by id.
  var related: [String: AnyJSON] = [:]
  /// Files in `v1/assets/` this record needs, or needed before it was deleted.
  var assets: [String] = []
  /// New records a merge made for work that did not fit into this one. They
  /// are stored on their own and are not part of this file.
  var extras: [String: AnyJSON] = [:]

  private enum CodingKeys: String, CodingKey {
    case format, kind, id, device, edits, updatedAt, deletedAt, payload, related, assets
  }

  var isDeleted: Bool { deletedAt != nil }
}

/// Pure rules for combining copies. No I/O, so they are unit tested.
enum FolderRules {
  /// True when `a` has seen every edit in `b`.
  static func covers(_ a: EditVector, _ b: EditVector) -> Bool {
    b.allSatisfy { (a[$0.key] ?? 0) >= $0.value }
  }

  static func joined(_ a: EditVector, _ b: EditVector) -> EditVector {
    a.merging(b) { max($0, $1) }
  }

  /// The one state a set of copies stands for. Every device that sees the same
  /// copies gets the same answer, whatever order they arrive in.
  static func resolve(_ copies: [FolderRecord], merge: FolderKind.Merge) -> FolderRecord? {
    let latest = copies.filter { copy in
      !copies.contains { covers($0.edits, copy.edits) && !covers(copy.edits, $0.edits) }
    }
    let ordered = latest.sorted { ($0.updatedAt, $0.device) < ($1.updatedAt, $1.device) }
    guard var result = ordered.first else { return nil }
    for next in ordered.dropFirst() { result = combine(older: result, newer: next, merge: merge) }
    return result
  }

  /// Two edits that did not know about each other. The later one wins, and what
  /// can be kept from the other one is: its chat turns and its related rows.
  /// A deletion only covers what it had seen, so an edit it never saw stays.
  static func combine(older: FolderRecord, newer: FolderRecord, merge: FolderKind.Merge) -> FolderRecord {
    var result = older.isDeleted || !newer.isDeleted ? newer : older
    result.edits = joined(older.edits, newer.edits)
    result.updatedAt = max(older.updatedAt, newer.updatedAt)
    result.extras = older.extras.merging(newer.extras) { _, new in new }
    result.assets = Array(Set(older.assets).union(newer.assets)).sorted()
    guard let oldPayload = older.payload, let newPayload = newer.payload else { return result }
    // Equal vectors are the same edit seen twice.
    if older.edits != newer.edits, let merged = merge(oldPayload, newPayload) {
      result.payload = merged.payload
      result.extras.merge(merged.extras) { _, new in new }
    }
    result.related = older.related.merging(newer.related) { _, new in new }
    return result
  }

  static func combine(_ a: FolderRecord, _ b: FolderRecord, merge: FolderKind.Merge) -> FolderRecord {
    let ordered = (a.updatedAt, a.device) < (b.updatedAt, b.device) ? (a, b) : (b, a)
    return combine(older: ordered.0, newer: ordered.1, merge: merge)
  }

  /// Joins two versions of one list that only grows, such as a chat. Nothing is
  /// lost or repeated: the shared start, then what only the older one has, then
  /// the newer one, so the list ends with the turns that led to the kept design.
  static func mergeHistory<Item: Identifiable>(
    older: [Item], newer: [Item], pick: (_ older: Item, _ newer: Item) -> Item = { $1 }
  ) -> [Item] {
    let oldByID = Dictionary(older.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    let newIDs = Set(newer.map(\.id))
    var shared = 0
    while shared < min(older.count, newer.count), older[shared].id == newer[shared].id { shared += 1 }
    var result = newer[..<shared].map { $0 }
    result += older[shared...].filter { !newIDs.contains($0.id) }
    result += newer[shared...]
    return result.map { item in oldByID[item.id].map { pick($0, item) } ?? item }
  }
}

/// How one synced type travels. The app supplies what only it knows.
public struct FolderKind: Sendable {
  /// Combines two payloads edited at the same time. Nil keeps the newer one.
  public typealias Merge = @Sendable (_ older: FolderPayload, _ newer: FolderPayload) -> Merged?

  public struct Merged: Sendable {
    let payload: FolderPayload
    let extras: [String: FolderPayload]

    /// `extras` are new records, by id, for work the merged one has no room
    /// for. The same two copies must always give the same ids, see `stableID`.
    public init(_ payload: FolderPayload, extras: [String: FolderPayload] = [:]) {
      self.payload = payload
      self.extras = extras
    }
  }

  /// A UUID that every device derives from the same text.
  public static func stableID(_ seed: String) -> String {
    func hash(_ start: UInt64) -> UInt64 {
      seed.utf8.reduce(start) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }
    }
    let hex = Array(String(format: "%016llx%016llx", hash(0xcbf2_9ce4_8422_2325), hash(0x9e37_79b9_7f4a_7c15)))
    return [0..<8, 8..<12, 12..<16, 16..<20, 20..<32].map { String(hex[$0]) }.joined(separator: "-")
  }

  /// Append-only rows of another kind that belong to a record of this one.
  public struct Related: Sendable {
    let kind: String
    let parentKey: String
    let orderKey: String
    /// Newest rows that travel. Older ones stay on the device that has them.
    let limit: Int

    public init(kind: String, parentKey: String, orderKey: String, limit: Int) {
      self.kind = kind
      self.parentKey = parentKey
      self.orderKey = orderKey
      self.limit = limit
    }
  }

  /// A record of another kind this one is about, named by a payload field. A
  /// new record waits until its parent is here or known to be deleted.
  public struct Parent: Sendable {
    let kind: String
    let key: String

    public init(kind: String, key: String) {
      self.kind = kind
      self.key = key
    }
  }

  let kind: String
  let related: Related?
  let parent: Parent?
  let isReadable: @Sendable (Data) -> Bool
  let isSettled: @Sendable (Data) -> Bool
  /// Top-level payload fields that mean something on one device only.
  let deviceFields: Set<String>
  let merge: Merge
  let assetIDs: @Sendable (_ payloads: [Data]) -> Set<String>

  /// - Parameters:
  ///   - isReadable: whether this build understands a payload. One it does not
  ///     is skipped, never replaced.
  ///   - isSettled: false holds a record back for now, such as a chat whose
  ///     build is still running here.
  public init(
    kind: String, related: Related? = nil, parent: Parent? = nil,
    deviceFields: Set<String> = [],
    isReadable: @escaping @Sendable (Data) -> Bool,
    isSettled: @escaping @Sendable (Data) -> Bool = { _ in true },
    merge: @escaping Merge,
    assetIDs: @escaping @Sendable (_ payloads: [Data]) -> Set<String>
  ) {
    self.kind = kind
    self.related = related
    self.parent = parent
    self.isReadable = isReadable
    self.isSettled = isSettled
    self.deviceFields = deviceFields
    self.merge = merge
    self.assetIDs = assetIDs
  }

  /// `mergeHistory` for app code, which cannot see the internal rules.
  public static func mergeHistory<Item: Identifiable>(
    older: [Item], newer: [Item], pick: (_ older: Item, _ newer: Item) -> Item = { $1 }
  ) -> [Item] {
    FolderRules.mergeHistory(older: older, newer: newer, pick: pick)
  }
}
