import Foundation
import Supabase
import XCTest
@testable import DataKit

private struct ModelNote: SyncRecord {
  static let kind = "notes"
  let id: String
  var title: String
}

/// Decoded copy of a pushed row's payload, for comparing against the model.
private struct PayloadMirror: Decodable {
  let id: String?
  let title: String?
}

private struct ModelRow: Equatable {
  var title: String
  var deleted: Bool
  var dirty: Bool
  var clock: Int64
}

private struct RemoteSpec {
  let id: String
  let title: String
  let clock: Int64
  let deleted: Bool
}

/// SplitMix64: a small deterministic PRNG so a failure reproduces from its seed.
private struct SplitMix64 {
  var state: UInt64

  init(seed: UInt64) { state = seed }

  mutating func next() -> UInt64 {
    state &+= 0x9E3779B97F4A7C15
    var z = state
    z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
    z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
    return z ^ (z >> 31)
  }

  mutating func nextInt(_ bound: Int) -> Int {
    precondition(bound > 0)
    return Int(next() % UInt64(bound))
  }

  mutating func pick<T>(_ values: [T]) -> T { values[nextInt(values.count)] }
}

/// Counts stillValid checks so a test can prove how often the fence runs.
/// The first `validChecks` calls return true; every later call returns false.
private final class StillValidGate: @unchecked Sendable {
  private let lock = NSLock()
  private var checks = 0
  private let validChecks: Int

  init(validChecks: Int) {
    self.validChecks = validChecks
  }

  var checkCount: Int {
    lock.lock()
    defer { lock.unlock() }
    return checks
  }

  func isValid() -> Bool {
    lock.lock()
    defer { lock.unlock() }
    checks += 1
    return checks <= validChecks
  }
}

/// Seeded model-based test: a dictionary keyed by owner mirrors the store over
/// random save, delete, setOwner, adoptLocalRows and applyRemote sequences.
/// After every step the store must fetch exactly the model's live rows for the
/// current owner, push exactly the model's dirty rows for that owner (each
/// carrying its own owner), and never surface a tombstone in fetch.
final class LocalStoreModelTests: XCTestCase {
  private let owners = [LocalStore.localOwner, "user-a", "user-b"]
  private let ids = ["a", "b", "c", "d", "e", "f"]

  func testRandomSequencesMatchDictionaryModel() throws {
    let seeds: [UInt64] = [1, 42, 0x5EED, 12345, 987_654_321, 0xDEAD_BEEF, 20_261_212, 7]
    for seed in seeds {
      try runSequence(seed: seed, steps: 64)
    }
  }

  func testApplyingSameRemotePageTwiceEqualsOnce() throws {
    let store = try LocalStore(path: nil)
    try store.setOwner("user-a")
    try store.save(ModelNote(id: "keep", title: "local"))
    try store.save(ModelNote(id: "gone", title: "local gone"))
    try store.delete(ModelNote.self, id: "gone")

    let now = SyncRules.nowMs()
    let future = now + 3_153_600_000_000
    let page = [
      // Stale against the dirty local row: must lose.
      RemoteSpec(id: "keep", title: "stale remote", clock: 1, deleted: false),
      // New id: inserted live.
      RemoteSpec(id: "fresh", title: "from server", clock: future, deleted: false),
      // Stale against the dirty local tombstone: must not resurrect it.
      RemoteSpec(id: "gone", title: "zombie", clock: 2, deleted: false),
      // Remote tombstone for an unknown id: stays invisible.
      RemoteSpec(id: "remote-dead", title: "dead", clock: future, deleted: true),
    ]
    let rows = try page.map { try wireRow(spec: $0, owner: "user-a") }
    try store.applyRemote(kind: ModelNote.kind, owner: "user-a", rows: rows, stillValid: { true })
    let afterFirst = try projections(store: store, currentOwner: "user-a")
    try store.applyRemote(kind: ModelNote.kind, owner: "user-a", rows: rows, stillValid: { true })
    let afterSecond = try projections(store: store, currentOwner: "user-a")
    XCTAssertEqual(afterSecond, afterFirst, "applying the same remote page twice must equal once")

    XCTAssertEqual(try store.fetchAll(ModelNote.self).map(\.id), ["fresh", "keep"])
    XCTAssertEqual(try store.fetchAll(ModelNote.self).first { $0.id == "keep" }?.title, "local")
    XCTAssertEqual(
      try store.dirtyRows(kind: ModelNote.kind, owner: "user-a").map(\.id).sorted(),
      ["gone", "keep"],
      "only the dirty local row and the dirty local tombstone are left to push"
    )

    try store.setOwner("user-b")
    XCTAssertTrue(try store.fetchAll(ModelNote.self).isEmpty, "another account must not fetch user-a rows")
    XCTAssertTrue(try store.dirtyRows(kind: ModelNote.kind, owner: "user-b").isEmpty, "another account must not push user-a rows")
    XCTAssertTrue(
      try store.dirtyRows(kind: ModelNote.kind, owner: "user-a").allSatisfy { $0.user_id == "user-a" },
      "every pushed row must carry its own owner"
    )
  }

  private func runSequence(seed: UInt64, steps: Int) throws {
    var rng = SplitMix64(seed: seed)
    let store = try LocalStore(path: nil)
    var model: [String: [String: ModelRow]] = [:]
    var currentOwner = LocalStore.localOwner
    // Remote clocks stay far from local edit clocks (epoch ms, plus small
    // increments): near zero always loses to a dirty row, and 100 or 200 years
    // past the test start always beats one, except against a dirty row already
    // bumped past that same value, which the model tracks exactly. That keeps
    // the model's win/lose call identical to the store's.
    let base = SyncRules.nowMs()
    let futureClocks: [Int64] = [base + 3_153_600_000_000, base + 6_307_200_000_000]

    for step in 0..<steps {
      let op: String
      switch rng.nextInt(100) {
      case 0..<35: // save under the current owner
        let id = rng.pick(ids)
        let title = "title-\(rng.nextInt(1_000_000))"
        op = "save(id:\(id),title:\(title)) under \(currentOwner)"
        try store.save(ModelNote(id: id, title: title))
        var rows = model[currentOwner] ?? [:]
        rows[id] = ModelRow(
          title: title, deleted: false, dirty: true,
          clock: SyncRules.nextEditClock(previous: rows[id]?.clock)
        )
        model[currentOwner] = rows

      case 35..<55: // delete under the current owner (no-op if the row is absent)
        let id = rng.pick(ids)
        op = "delete(id:\(id)) under \(currentOwner)"
        try store.delete(ModelNote.self, id: id)
        var rows = model[currentOwner] ?? [:]
        if var row = rows[id] {
          row.deleted = true
          row.dirty = true
          row.clock = SyncRules.nextEditClock(previous: row.clock)
          rows[id] = row
          model[currentOwner] = rows
        }

      case 55..<70: // setOwner
        let target = rng.pick(owners)
        op = "setOwner(\(target))"
        currentOwner = target
        try store.setOwner(target == LocalStore.localOwner ? nil : target)
        XCTAssertEqual(store.ownerId, target, "seed=\(seed) step=\(step) op=\(op)")

      case 70..<80: // adoptLocalRows
        let target = rng.pick(owners)
        op = "adoptLocalRows(into:\(target))"
        let expected: Int
        if target == LocalStore.localOwner || !(model[target] ?? [:]).isEmpty {
          expected = 0
        } else {
          expected = (model[LocalStore.localOwner] ?? [:]).count
        }
        let adopted = try store.adoptLocalRows(into: target)
        XCTAssertEqual(adopted, expected, "seed=\(seed) step=\(step) op=\(op)")
        if expected > 0 {
          var moved: [String: ModelRow] = [:]
          for (id, row) in model[LocalStore.localOwner] ?? [:] {
            var copy = row
            copy.dirty = true
            moved[id] = copy
          }
          model[target] = moved
          model[LocalStore.localOwner] = [:]
        }

      default: // applyRemote, applied twice to the store and once to the model
        let owner = rng.pick(owners)
        var pageIds: [String] = []
        let pageCount = rng.nextInt(3) + 1
        while pageIds.count < pageCount {
          let id = rng.pick(ids)
          if !pageIds.contains(id) { pageIds.append(id) }
        }
        var page: [RemoteSpec] = []
        for id in pageIds {
          let clock: Int64
          if rng.nextInt(100) < 70 {
            clock = Int64(rng.nextInt(1_000_000) + 1)
          } else {
            clock = rng.pick(futureClocks)
          }
          page.append(RemoteSpec(
            id: id, title: "remote-\(rng.nextInt(1_000_000))", clock: clock,
            deleted: rng.nextInt(100) < 25
          ))
        }
        op = "applyRemote(owner:\(owner),rows:\(page))"
        let rows = try page.map { try wireRow(spec: $0, owner: owner) }
        try store.applyRemote(kind: ModelNote.kind, owner: owner, rows: rows, stillValid: { true })
        let afterFirst = try projections(store: store, currentOwner: currentOwner)
        try store.applyRemote(kind: ModelNote.kind, owner: owner, rows: rows, stillValid: { true })
        let afterSecond = try projections(store: store, currentOwner: currentOwner)
        XCTAssertEqual(
          afterSecond, afterFirst,
          "seed=\(seed) step=\(step) op=\(op): applying the same remote page twice must equal once"
        )
        var perOwner = model[owner] ?? [:]
        for spec in page {
          if let local = perOwner[spec.id], local.dirty, spec.clock < local.clock {
            continue // a dirty local row beats a stale remote copy
          }
          perOwner[spec.id] = ModelRow(title: spec.title, deleted: spec.deleted, dirty: false, clock: spec.clock)
        }
        model[owner] = perOwner
      }

      try assertMatchesModel(
        store: store, model: model, currentOwner: currentOwner,
        context: "seed=\(seed) step=\(step) op=\(op)"
      )
    }
  }

  /// Fetch must return exactly the model's live rows for the owner, the push
  /// queue must return exactly the model's dirty rows for that owner (each
  /// carrying its own owner id), and no tombstone may appear in fetch.
  private func assertMatchesModel(
    store: LocalStore, model: [String: [String: ModelRow]], currentOwner: String, context: String
  ) throws {
    for owner in owners {
      try store.setOwner(owner == LocalStore.localOwner ? nil : owner)
      let rows = model[owner] ?? [:]
      let fetched = try store.fetchAll(ModelNote.self)
      let live = rows.filter { !$0.value.deleted }.sorted { $0.key < $1.key }
      XCTAssertEqual(fetched.map(\.id), live.map(\.key), "\(context): fetch for \(owner) must be its live rows only")
      XCTAssertEqual(fetched.map(\.title), live.map(\.value.title), "\(context): fetch titles for \(owner)")
      let tombstoned = Set(rows.filter { $0.value.deleted }.map(\.key))
      XCTAssertTrue(
        Set(fetched.map(\.id)).isDisjoint(with: tombstoned),
        "\(context): a tombstone for \(owner) resurfaced in fetch"
      )

      let pushed = try store.dirtyRows(kind: ModelNote.kind, owner: owner)
      XCTAssertEqual(
        Set(pushed.map(\.id)), Set(rows.filter { $0.value.dirty }.map(\.key)),
        "\(context): dirty rows for \(owner) must be its dirty model rows only"
      )
      for row in pushed {
        XCTAssertEqual(row.user_id, owner, "\(context): a pushed row must carry its own owner")
        guard let expected = rows[row.id] else {
          XCTFail("\(context): pushed row \(row.id) is not in the model for \(owner)")
          continue
        }
        XCTAssertEqual(row.deleted_at != nil, expected.deleted, "\(context): pushed tombstone flag for \(owner)/\(row.id)")
        let payload = decodedPayload(row)
        XCTAssertEqual(payload?.id, row.id, "\(context): pushed payload id for \(owner)/\(row.id)")
        XCTAssertEqual(payload?.title, expected.title, "\(context): pushed payload title for \(owner)/\(row.id)")
      }

      if owner != LocalStore.localOwner {
        let localLive = (model[LocalStore.localOwner] ?? [:]).values.filter { !$0.deleted }.count
        XCTAssertEqual(
          try store.localLeftoverCount(), localLive,
          "\(context): signed-out leftovers while \(owner) is current"
        )
      }
    }
    try store.setOwner(currentOwner == LocalStore.localOwner ? nil : currentOwner)
    XCTAssertEqual(store.ownerId, currentOwner, "\(context): owner restored after checking")
  }

  /// Everything observable about the store, one owner at a time: what fetch can
  /// see and what a push would send. Restores the current owner afterwards.
  private func projections(store: LocalStore, currentOwner: String) throws -> [String] {
    var lines: [String] = []
    for owner in owners {
      try store.setOwner(owner == LocalStore.localOwner ? nil : owner)
      let visible = try store.fetchAll(ModelNote.self).map { "\($0.id)=\($0.title)" }
      lines.append("\(owner) fetch: \(visible.joined(separator: ","))")
      let dirty = try store.dirtyRows(kind: ModelNote.kind, owner: owner)
        .sorted { $0.id < $1.id }
        .map { row -> String in
          let payload = decodedPayload(row)
          return "\(row.id) user=\(row.user_id) deleted=\(row.deleted_at != nil) title=\(payload?.title ?? "?")"
        }
      lines.append("\(owner) push: \(dirty.joined(separator: ","))")
    }
    try store.setOwner(currentOwner == LocalStore.localOwner ? nil : currentOwner)
    return lines
  }

  private func decodedPayload(_ row: LocalStore.WireRow) -> PayloadMirror? {
    do {
      return try JSONDecoder().decode(PayloadMirror.self, from: JSONEncoder().encode(row.payload))
    } catch {
      return nil
    }
  }

  private func wireRow(spec: RemoteSpec, owner: String) throws -> LocalStore.WireRow {
    let payload = try JSONDecoder().decode(
      AnyJSON.self, from: JSONEncoder().encode(ModelNote(id: spec.id, title: spec.title))
    )
    return LocalStore.WireRow(
      id: spec.id, user_id: owner, payload: payload,
      client_updated_at: spec.clock, deleted_at: spec.deleted ? spec.clock : nil
    )
  }

  // MARK: - applyRemote fence (stillValid)

  private func fenceRow(id: String, userID: String, title: String, clock: Int64) throws -> LocalStore.WireRow {
    let payload = try JSONDecoder().decode(
      AnyJSON.self, from: JSONEncoder().encode(ModelNote(id: id, title: title))
    )
    return LocalStore.WireRow(
      id: id, user_id: userID, payload: payload, client_updated_at: clock, deleted_at: nil
    )
  }

  func testApplyRemoteStillValidFalseFromStartAppliesNoRows() throws {
    let store = try LocalStore(path: nil)
    // The account changed after the pull started, which is exactly what
    // SyncEngine's stillValid then reports: its captured owner no longer
    // matches the store's current owner.
    try store.setOwner("user-b")
    let rows = [
      try fenceRow(id: "r1", userID: "user-a", title: "one", clock: 1),
      try fenceRow(id: "r2", userID: "user-a", title: "two", clock: 2),
    ]

    XCTAssertThrowsError(
      try store.applyRemote(kind: ModelNote.kind, owner: "user-a", rows: rows, stillValid: { false })
    ) { error in
      XCTAssertTrue(error is CancellationError, "a stale page must be refused as cancellation, got \(error)")
    }

    try store.setOwner("user-a")
    XCTAssertTrue(try store.fetchAll(ModelNote.self).isEmpty, "no row from a refused page may be applied")
    XCTAssertTrue(try store.dirtyRows(kind: ModelNote.kind, owner: "user-a").isEmpty)

    try store.setOwner("user-b")
    XCTAssertTrue(
      try store.fetchAll(ModelNote.self).isEmpty,
      "the new account must not inherit the refused page"
    )
    XCTAssertTrue(try store.dirtyRows(kind: ModelNote.kind, owner: "user-b").isEmpty)
  }

  func testApplyRemoteChecksStillValidOnceNotPerRow() throws {
    let store = try LocalStore(path: nil)
    try store.setOwner("user-a")
    // True for the page-start check, false from then on: the flip lands
    // mid-page for any fence that re-checks while merging rows.
    let gate = StillValidGate(validChecks: 1)
    let rows = [
      try fenceRow(id: "r1", userID: "user-a", title: "one", clock: 1),
      try fenceRow(id: "r2", userID: "user-a", title: "two", clock: 2),
      try fenceRow(id: "r3", userID: "user-a", title: "three", clock: 3),
    ]

    try store.applyRemote(kind: ModelNote.kind, owner: "user-a", rows: rows, stillValid: gate.isValid)

    // applyRemote evaluates stillValid once, before its loop, so a mid-page
    // flip does not truncate this page: every row is applied and SyncEngine
    // re-checks the fence between pages instead.
    XCTAssertEqual(gate.checkCount, 1, "the fence is evaluated once per page, not once per row")
    XCTAssertEqual(try store.fetchAll(ModelNote.self).map(\.id), ["r1", "r2", "r3"])

    // The same flip fences the next page outright, leaving this page intact.
    let late = try fenceRow(id: "r4", userID: "user-a", title: "four", clock: 4)
    XCTAssertThrowsError(
      try store.applyRemote(kind: ModelNote.kind, owner: "user-a", rows: [late], stillValid: gate.isValid)
    ) { error in
      XCTAssertTrue(error is CancellationError, "a fenced page must be refused as cancellation, got \(error)")
    }
    XCTAssertEqual(gate.checkCount, 2)
    XCTAssertEqual(try store.fetchAll(ModelNote.self).map(\.id), ["r1", "r2", "r3"])
  }

  func testApplyRemoteStoresRowUnderOwnerArgumentNotWireRowUserID() throws {
    let store = try LocalStore(path: nil)
    try store.setOwner("user-a")

    // The wire row names a different account than the owner argument.
    // Production pulls are fenced by SyncEngine's eq("user_id") filter, so
    // this pins caller-error semantics only: rows land under the explicit
    // owner argument, never under the wire row's own user_id.
    let mismatched = try fenceRow(id: "m1", userID: "user-b", title: "remote", clock: 1)
    try store.applyRemote(kind: ModelNote.kind, owner: "user-a", rows: [mismatched], stillValid: { true })

    XCTAssertEqual(
      try store.fetchAll(ModelNote.self).map(\.title), ["remote"],
      "the row is stored under the owner argument"
    )

    try store.setOwner("user-b")
    XCTAssertTrue(
      try store.fetchAll(ModelNote.self).isEmpty,
      "the row must never appear under the wire row's user_id owner"
    )

    // applyRemote inserts clean rows, so edit locally to make the row dirty
    // and pushable before asking dirtyRows for it.
    try store.setOwner("user-a")
    try store.save(ModelNote(id: "m1", title: "edited"))

    let dirty = try store.dirtyRows(kind: ModelNote.kind, owner: "user-a")
    XCTAssertEqual(dirty.map(\.id), ["m1"])
    XCTAssertEqual(
      dirty.first?.user_id, "user-a",
      "dirtyRows stamps its owner argument, never the mismatched wire user_id"
    )
    XCTAssertTrue(try store.dirtyRows(kind: ModelNote.kind, owner: "user-b").isEmpty)
  }
}
