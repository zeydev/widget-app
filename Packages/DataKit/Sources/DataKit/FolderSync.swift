import Foundation
import Supabase

/// Photos the records point at, by id. The app keeps them in its own folder.
public struct FolderAssets: Sendable {
  let read: @Sendable (String) -> Data?
  let write: @Sendable (String, Data) throws -> Void

  public init(read: @escaping @Sendable (String) -> Data?, write: @escaping @Sendable (String, Data) throws -> Void) {
    self.read = read
    self.write = write
  }
}

/// What one pass did, for the app to show and act on.
public struct FolderReport: Equatable, Sendable {
  /// Ids whose local row changed, by kind.
  public internal(set) var changed: [String: Set<String>] = [:]
  public internal(set) var newPhotos = 0
  /// Records and photos that are still downloading.
  public internal(set) var waiting = 0
  public internal(set) var waitingPhotos = 0
  /// Photos that are neither here nor in the folder. The device that has them
  /// may not have sent them yet.
  public internal(set) var missingPhotos: Set<String> = []
  /// Damaged, or written by a newer app. Left alone.
  public internal(set) var skipped: Set<String> = []
  /// Could not be read or written this time, such as with no space left.
  public internal(set) var failed = 0
  /// Something was edited during the pass. Run another one.
  public internal(set) var needsAnotherPass = false

  public var changedAnything: Bool { !changed.isEmpty || newPhotos > 0 }

  public init() {}
}

/// Brings the local store and the shared folder to the same state. Every step is
/// safe to repeat and safe to interrupt. The rules are in the DataKit README.
public struct FolderSync: Sendable {
  let store: LocalStore
  let files: FolderFiles
  let kinds: [FolderKind]
  let assets: FolderAssets
  let owner: String
  let device: String
  /// False once the folder may belong to another account. Checked before each write.
  let isCurrent: @Sendable () -> Bool
  var now: @Sendable () -> Date = { Date() }

  /// A photo nothing uses any more waits this long. A saved chat's deletion can
  /// arrive before the widget that took over its photo, and another device can
  /// send a photo ahead of its record.
  static let unusedPhotoAge: TimeInterval = 30 * 24 * 60 * 60

  public init(
    store: LocalStore, files: FolderFiles, kinds: [FolderKind], assets: FolderAssets,
    owner: String, device: String, isCurrent: @escaping @Sendable () -> Bool
  ) {
    self.store = store
    self.files = files
    self.kinds = kinds
    self.assets = assets
    self.owner = owner
    self.device = device
    self.isCurrent = isCurrent
  }

  private struct Pass {
    var report = FolderReport()
    var folderAssets: Set<String> = []
    var usedAssets: Set<String> = []
    /// When the last record that named a photo was deleted.
    var releasedAssets: [String: Date] = [:]
    /// Ids known to be live here, or known to be deleted, by kind.
    var live: [String: Set<String>] = [:]
    var deleted: [String: Set<String>] = [:]
    /// False when some record could not be seen, so its photos are unknown.
    var sawEverything = true
  }

  /// Throws `CancellationError` when the account changed, and any error that
  /// stops the whole folder from being read.
  // ponytail: reads every record each time, which is fine for a personal
  // library. Skip files by date and size if one grows into the thousands.
  public func run() throws -> FolderReport {
    guard FolderFiles.isSafeName(device) else { throw CocoaError(.fileReadInvalidFileName) }
    var pass = Pass()
    pass.folderAssets = Set(try files.names(in: files.assetsDirectory).compactMap {
      $0.hasSuffix(".jpg") ? String($0.dropLast(4)) : nil
    })
    for kind in kinds { try sync(kind, &pass) }
    try removeUnusedPhotos(&pass)
    return pass.report
  }

  private func check() throws {
    guard isCurrent() else { throw CancellationError() }
  }

  private func sync(_ kind: FolderKind, _ pass: inout Pass) throws {
    try check()
    let rows = Dictionary(uniqueKeysWithValues: try store.folderRows(kind: kind.kind, owner: owner).map { ($0.id, $0) })
    let related = try relatedRows(kind)
    for row in rows.values {
      if row.deletedAt == nil {
        pass.live[kind.kind, default: []].insert(row.id)
      } else {
        pass.deleted[kind.kind, default: []].insert(row.id)
      }
    }
    let ids = Set(try files.names(in: files.kindDirectory(kind.kind))).union(rows.keys)
    for id in ids.sorted() {
      try check()
      do {
        try sync(kind, id, row: rows[id], related: related[id] ?? [:], known: ids, &pass)
      } catch let error as CancellationError {
        throw error
      } catch {
        pass.report.failed += 1
        pass.sawEverything = false
      }
    }
  }

  private func relatedRows(_ kind: FolderKind) throws -> [String: [String: Data]] {
    guard let related = kind.related else { return [:] }
    var found: [String: [String: Data]] = [:]
    for row in try store.folderRows(kind: related.kind, owner: owner) where row.deletedAt == nil {
      guard let parent = Self.json(row.payload)?.field(related.parentKey)?.text else { continue }
      found[parent, default: [:]][row.id] = row.payload
    }
    return found
  }

  // MARK: One record

  private func sync(
    _ kind: FolderKind, _ id: String, row: FolderRow?, related: [String: Data], known: Set<String>, _ pass: inout Pass
  ) throws {
    guard FolderFiles.isSafeName(id) else { return note(id, skipped: &pass) }
    // Keys this device has. They leave as stand-ins and come back whole.
    let here = LocalText(payload: row.flatMap { Self.json($0.payload) }, related: related.compactMapValues(Self.json), kind)

    let live = row.flatMap { $0.deletedAt == nil ? $0.payload : nil }
    let localAssets = live.map { kind.assetIDs([$0] + related.values) } ?? []
    pass.usedAssets.formUnion(localAssets)

    let found = try copies(kind, id, here: here)
    if found.isWaiting {
      pass.report.waiting += 1
      pass.sawEverything = false
      return
    }
    if found.hasUnreadable || (found.ownIsDamaged && row == nil) { note(id, skipped: &pass) }
    // Written here by a newer Sill. This build must not write over it.
    if found.ownIsNewer { return }
    if row?.isUnreadable == true {
      pass.sawEverything = false
      return
    }
    // Not finished here yet. It goes, and takes in changes, once it is.
    if let live, !kind.isSettled(live) {
      pass.usedAssets.formUnion(found.copies.flatMap(\.assets))
      return
    }

    let folder = FolderRules.resolve(found.copies, merge: kind.merge)
    guard var result = try outcome(kind, id, row: row, related: related, assets: localAssets, folder: folder) else { return }
    // Joining copies adds up their lists. Only what the result shows may travel.
    if !result.isDeleted { result.assets = Self.photos(of: result, kind) }

    // Local first. If Sill stops before the file is written, the next pass sees
    // that the folder is behind and writes it.
    let content = differs(result, from: row, kind) || addsRelated(result, to: related) ? result : nil
    if let content, !content.isDeleted, let parent = kind.parent, let parentID = content.payload?.field(parent.key)?.text,
       pass.live[parent.kind]?.contains(parentID) != true, pass.deleted[parent.kind]?.contains(parentID) != true {
      // Its widget is on the way. Showing it now would make it look orphaned.
      pass.report.waiting += 1
      pass.sawEverything = false
      return
    }
    if row != nil || !result.isDeleted {
      let added = try store.settle(
        kind: kind.kind, owner: owner, id: id, expectedClock: row?.clock,
        content: content.map { withDeviceFields($0, from: live, kind) }, edits: result.edits,
        relatedKind: kind.related?.kind,
        // One in the folder already, live or deleted, arrives by itself.
        extras: result.extras.filter { !known.contains($0.key) && FolderFiles.isSafeName($0.key) }
      )
      guard let added else {
        pass.report.needsAnotherPass = true
        pass.sawEverything = false
        return
      }
      if result.isDeleted, let relatedKind = kind.related?.kind, !related.isEmpty {
        try store.deleteRelated(kind: relatedKind, owner: owner, ids: Array(related.keys))
      }
      if !added.isEmpty {
        pass.report.changed[kind.kind, default: []].formUnion(added)
        pass.report.needsAnotherPass = true
        pass.sawEverything = false
      }
      if content != nil { pass.report.changed[kind.kind, default: []].insert(id) }
    }

    if result.isDeleted {
      pass.deleted[kind.kind, default: []].insert(id)
      pass.live[kind.kind]?.remove(id)
      let deleted = Date(timeIntervalSince1970: Double(result.deletedAt ?? result.updatedAt) / 1000)
      for photo in result.assets { pass.releasedAssets[photo] = max(deleted, pass.releasedAssets[photo] ?? deleted) }
    } else {
      pass.live[kind.kind, default: []].insert(id)
      pass.deleted[kind.kind]?.remove(id)
      pass.usedAssets.formUnion(result.assets)
      try movePhotos(result.assets, &pass)
    }

    let isInFolder = folder.map { FolderRules.covers($0.edits, result.edits) } ?? false
    if !isInFolder || found.ownIsDamaged { try writeOwnCopy(result, here: here, kind) }
    if result.isDeleted { try removeCopies(found.copies, coveredBy: result) }
  }

  /// The state both sides should have, or nil when there is nothing to do.
  private func outcome(
    _ kind: FolderKind, _ id: String, row: FolderRow?, related: [String: Data],
    assets: Set<String>, folder: FolderRecord?
  ) throws -> FolderRecord? {
    guard let row else { return folder }
    // Made and thrown away before it ever left this device.
    if row.deletedAt != nil, row.edits == nil, folder == nil { return nil }
    let seen = row.edits ?? [:]
    var mine = FolderRecord(
      kind: kind.kind, id: id, device: device, edits: seen, updatedAt: row.clock, deletedAt: row.deletedAt
    )
    if row.deletedAt == nil {
      guard let payload = Self.json(row.payload) else { throw CocoaError(.coderReadCorrupt) }
      mine.payload = payload.removing(kind.deviceFields)
      mine.related = newest(related, kind)
      mine.assets = assets.sorted()
    } else {
      // Remembers which photos it had, so they can be cleaned up later.
      mine.assets = folder?.assets ?? []
    }

    guard let folder else {
      if row.hasNewEdits { mine.edits = bumped(seen, folder: nil) }
      return mine
    }
    if row.hasNewEdits {
      if FolderRules.covers(seen, folder.edits) {
        mine.edits = bumped(seen, folder: folder)
        return mine
      }
      // Both sides changed. A device that starts over, or was restored, often
      // has exactly what the folder has; that is no edit.
      if folder.isDeleted == mine.isDeleted, folder.payload == mine.payload {
        var same = folder
        same.edits = FolderRules.joined(seen, folder.edits)
        return same
      }
      var both = FolderRules.combine(mine, folder, merge: kind.merge)
      both.edits = bumped(seen, folder: folder)
      return both
    }
    if FolderRules.covers(folder.edits, seen) { return folder }
    // The folder is behind, or lost its files. Nothing missing there is a delete.
    if FolderRules.covers(seen, folder.edits) { return mine }
    var both = FolderRules.combine(mine, folder, merge: kind.merge)
    both.edits = bumped(seen, folder: folder)
    return both
  }

  private func bumped(_ seen: EditVector, folder: FolderRecord?) -> EditVector {
    var edits = FolderRules.joined(seen, folder?.edits ?? [:])
    edits[device] = (edits[device] ?? 0) + 1
    return edits
  }

  private func differs(_ result: FolderRecord, from row: FolderRow?, _ kind: FolderKind) -> Bool {
    guard let row else { return true }
    if result.isDeleted != (row.deletedAt != nil) { return true }
    return !result.isDeleted && result.payload != Self.json(row.payload)?.removing(kind.deviceFields)
  }

  private func addsRelated(_ result: FolderRecord, to related: [String: Data]) -> Bool {
    !result.isDeleted && result.related.keys.contains { related[$0] == nil }
  }

  /// What only this device knows stays with its row when the rest is replaced.
  private func withDeviceFields(_ record: FolderRecord, from live: Data?, _ kind: FolderKind) -> FolderRecord {
    guard !kind.deviceFields.isEmpty, case .object(var fields)? = record.payload else { return record }
    let old = live.flatMap(Self.json)
    for name in kind.deviceFields { fields[name] = old?.field(name) }
    var copy = record
    copy.payload = .object(fields)
    return copy
  }

  private func newest(_ related: [String: Data], _ kind: FolderKind) -> [String: AnyJSON] {
    guard let rule = kind.related else { return [:] }
    let rows = related.compactMap { id, payload in Self.json(payload).map { (id: id, payload: $0) } }
    let ordered = rows.sorted {
      ($0.payload.field(rule.orderKey)?.number ?? 0, $0.id) > ($1.payload.field(rule.orderKey)?.number ?? 0, $1.id)
    }
    return Dictionary(uniqueKeysWithValues: ordered.prefix(rule.limit).map { ($0.id, $0.payload) })
  }

  private func note(_ id: String, skipped pass: inout Pass) {
    pass.report.skipped.insert(id)
    pass.sawEverything = false
  }

  // MARK: Files

  private struct Copies {
    var copies: [FolderRecord] = []
    var isWaiting = false
    var hasUnreadable = false
    var ownIsDamaged = false
    var ownIsNewer = false
  }

  /// What this device has of a record, with the keys that never leave it.
  private struct LocalText {
    let payload: AnyJSON?
    let related: [String: AnyJSON]
    let secrets: LinkSecrets.Known

    init(payload: AnyJSON?, related: [String: AnyJSON], _ kind: FolderKind) {
      self.payload = payload
      self.related = related
      let newestFirst = related.sorted {
        func order(_ row: AnyJSON) -> Double { kind.related.flatMap { row.field($0.orderKey)?.number } ?? 0 }
        return (order($0.value), $0.key) > (order($1.value), $1.key)
      }
      secrets = LinkSecrets.Known(in: [payload].compactMap { $0 } + newestFirst.map(\.value))
    }
  }

  /// Worked out from the content, never taken from a file: a damaged list could
  /// name a photo that must stay on this device.
  private static func photos(of record: FolderRecord, _ kind: FolderKind) -> [String] {
    let rows = ([record.payload].compactMap { $0 } + record.related.values).compactMap { try? JSONEncoder().encode($0) }
    return kind.assetIDs(rows).filter(FolderFiles.isSafeName).sorted()
  }

  private func copies(_ kind: FolderKind, _ id: String, here: LocalText) throws -> Copies {
    var found = Copies()
    for name in try files.names(in: files.recordDirectory(kind.kind, id)) where name.hasSuffix(".json") {
      let writer = String(name.dropLast(".json".count))
      let url = files.recordURL(kind.kind, id, writer)
      guard files.state(url) == .current else {
        files.requestDownload(url)
        found.isWaiting = true
        continue
      }
      let data = try files.read(url)
      switch Self.decode(data, kind: kind, id: id, device: writer, here: here) {
      case .readable(let copy): found.copies.append(copy)
      case .newer:
        found.hasUnreadable = true
        if writer == device { found.ownIsNewer = true }
      case .damaged:
        // Its own file is the one a device may write again.
        if writer == device { found.ownIsDamaged = true } else { found.hasUnreadable = true }
      }
    }
    return found
  }

  private enum Decoded {
    case readable(FolderRecord)
    case newer
    case damaged
  }

  private static func decode(
    _ data: Data, kind: FolderKind, id: String, device: String, here: LocalText
  ) -> Decoded {
    struct Header: Decodable { let format: Int }
    let decoder = JSONDecoder()
    guard let header = try? decoder.decode(Header.self, from: data) else { return .damaged }
    guard header.format <= FolderRecord.currentFormat else { return .newer }
    guard let copy = try? decoder.decode(FolderRecord.self, from: data),
          copy.kind == kind.kind, copy.id == id, copy.device == device,
          !copy.edits.isEmpty, copy.edits.values.allSatisfy({ (1..<(1 << 52)).contains($0) }),
          (0..<(1 << 52)).contains(copy.updatedAt)
    else { return .damaged }
    if copy.isDeleted { return copy.payload == nil && copy.related.isEmpty ? .readable(copy) : .damaged }
    var clean = copy
    clean.payload = copy.payload.map { LinkSecrets.restore($0, like: here.payload, here.secrets).removing(kind.deviceFields) }
    clean.related = Dictionary(uniqueKeysWithValues: copy.related.map { relatedID, row in
      (relatedID, LinkSecrets.restore(row, like: here.related[relatedID], here.secrets))
    })
    guard let payload = clean.payload, payload.field("id")?.text == id,
          copy.related.allSatisfy({ relatedID, row in
            FolderFiles.isSafeName(relatedID) && row.field("id")?.text == relatedID
              && kind.related.map { row.field($0.parentKey)?.text == id } ?? false
          }),
          let bytes = try? JSONEncoder().encode(payload)
    else { return .damaged }
    guard kind.isReadable(bytes) else { return .newer }
    clean.assets = photos(of: clean, kind)
    return .readable(clean)
  }

  private func writeOwnCopy(_ record: FolderRecord, here: LocalText, _ kind: FolderKind) throws {
    var copy = record
    copy.format = FolderRecord.currentFormat
    copy.device = device
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    let secrets = LocalText(payload: record.payload, related: record.related, kind).secrets.joined(with: here.secrets)
    copy.payload = record.payload.map { LinkSecrets.hide($0, secrets) }
    copy.related = record.related.mapValues { LinkSecrets.hide($0, secrets) }
    let data = try encoder.encode(copy)
    try check()
    try files.write(data, to: files.recordURL(record.kind, record.id, device))
  }

  /// A deleted chat must not stay readable in the copies other devices left.
  /// If one of them has a newer edit, it writes its file again.
  private func removeCopies(_ copies: [FolderRecord], coveredBy tombstone: FolderRecord) throws {
    for copy in copies where !copy.isDeleted && copy.device != device
      && FolderRules.covers(tombstone.edits, copy.edits) {
      try check()
      try files.remove(files.recordURL(copy.kind, copy.id, copy.device))
    }
    // This device's own copy, when the deletion came from another one.
    if let own = copies.first(where: { $0.device == device && !$0.isDeleted }),
       copies.contains(where: { $0.isDeleted && FolderRules.covers($0.edits, own.edits) }) {
      try check()
      try files.remove(files.recordURL(own.kind, own.id, device))
    }
  }

  // MARK: Photos

  private func movePhotos(_ ids: [String], _ pass: inout Pass) throws {
    for id in ids where FolderFiles.isSafeName(id) {
      let url = files.assetURL(id)
      let here = assets.read(id)
      if let here, !pass.folderAssets.contains(id) {
        try check()
        try files.write(here, to: url)
        pass.folderAssets.insert(id)
      } else if here == nil, pass.folderAssets.contains(id) {
        guard files.state(url) == .current else {
          files.requestDownload(url)
          pass.report.waitingPhotos += 1
          continue
        }
        let data = try files.read(url)
        try check()
        try assets.write(id, data)
        pass.report.newPhotos += 1
      } else if here == nil {
        pass.report.missingPhotos.insert(id)
      }
    }
  }

  private func removeUnusedPhotos(_ pass: inout Pass) throws {
    guard pass.sawEverything else { return }
    for id in pass.folderAssets.subtracting(pass.usedAssets) {
      let url = files.assetURL(id)
      guard let sent = files.modified(url) else { continue }
      let since = max(sent, pass.releasedAssets[id] ?? sent)
      guard now().timeIntervalSince(since) > Self.unusedPhotoAge else { continue }
      try check()
      // Trying again later is fine.
      try? files.remove(url)
    }
  }

  static func json(_ data: Data) -> AnyJSON? { try? JSONDecoder().decode(AnyJSON.self, from: data) }
}

extension AnyJSON {
  func field(_ name: String) -> AnyJSON? {
    guard case .object(let fields) = self else { return nil }
    return fields[name]
  }

  func removing(_ names: Set<String>) -> AnyJSON {
    guard !names.isEmpty, case .object(let fields) = self else { return self }
    return .object(fields.filter { !names.contains($0.key) })
  }

  var text: String? {
    guard case .string(let value) = self else { return nil }
    return value
  }

  var number: Double? {
    switch self {
    case .integer(let value): Double(value)
    case .double(let value): value
    default: nil
    }
  }
}
