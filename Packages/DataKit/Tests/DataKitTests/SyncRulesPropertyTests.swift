import XCTest
@testable import DataKit

/// Hand-rolled SplitMix64 generator. Deterministic for a given seed, so a
/// failure can be reproduced from the seed logged in the assertion message.
private struct SeededGenerator {
  private var state: UInt64

  init(seed: UInt64) {
    state = seed
  }

  mutating func nextUInt64() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var z = state
    z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
    z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
    return z ^ (z >> 31)
  }

  mutating func nextInt64() -> Int64 {
    Int64(bitPattern: nextUInt64())
  }

  /// Mixes full-range values with small, realistic, and near-boundary clocks
  /// so the clamping path is exercised without relying on chance.
  mutating func nextClock() -> Int64 {
    switch nextUInt64() % 6 {
    case 0:
      return nextInt64()
    case 1:
      return Int64(nextUInt64() % 2_001) - 1_000
    case 2:
      return Int64(nextUInt64() % 2_000_000_000_000)
    case 3:
      return Int64.max - Int64(nextUInt64() % 10)
    case 4:
      return Int64.min + Int64(nextUInt64() % 10)
    default:
      return Int64(nextUInt64() % 101) - 50
    }
  }
}

final class SyncRulesPropertyTests: XCTestCase {
  func testNextEditClockIsStrictlyGreaterThanPreviousUnlessPreviousIsMax() {
    let seed: UInt64 = 0x5EED_0001
    var generator = SeededGenerator(seed: seed)
    for iteration in 0..<1_000 {
      let previous = generator.nextClock()
      let now = generator.nextClock()
      let result = SyncRules.nextEditClock(previous: previous, now: now)
      let message = "seed: \(seed) iteration: \(iteration) previous: \(previous) now: \(now) result: \(result)"
      if previous == Int64.max {
        XCTAssertEqual(result, Int64.max, message)
      } else {
        XCTAssertGreaterThan(result, previous, message)
      }
    }
  }

  func testNextEditClockEqualsMaxOfNowAndPreviousPlusOneClamped() {
    let seed: UInt64 = 0x5EED_0002
    var generator = SeededGenerator(seed: seed)
    for iteration in 0..<1_000 {
      let previous = generator.nextClock()
      let now = generator.nextClock()
      // Clamp instead of computing previous + 1 at Int64.max, which would trap.
      let expected: Int64
      if previous == Int64.max {
        expected = Int64.max
      } else {
        expected = max(now, previous + 1)
      }
      let result = SyncRules.nextEditClock(previous: previous, now: now)
      XCTAssertEqual(result, expected, "seed: \(seed) iteration: \(iteration) previous: \(previous) now: \(now) result: \(result) expected: \(expected)")
    }
  }

  func testNextEditClockWithNilPreviousEqualsNow() {
    let seed: UInt64 = 0x5EED_0003
    var generator = SeededGenerator(seed: seed)
    for iteration in 0..<1_000 {
      let now = generator.nextClock()
      XCTAssertEqual(SyncRules.nextEditClock(previous: nil, now: now), now, "seed: \(seed) iteration: \(iteration) now: \(now)")
    }
  }

  func testRemoteWinsIsMonotoneInRemoteClock() {
    let seed: UInt64 = 0x5EED_0004
    var generator = SeededGenerator(seed: seed)
    for iteration in 0..<1_000 {
      let local = generator.nextClock()
      let firstRemote = generator.nextClock()
      let secondRemote = generator.nextClock()
      let lowerRemote = min(firstRemote, secondRemote)
      let higherRemote = max(firstRemote, secondRemote)
      let lowerWins = SyncRules.remoteWins(localClock: local, remoteClock: lowerRemote)
      let higherWins = SyncRules.remoteWins(localClock: local, remoteClock: higherRemote)
      XCTAssertTrue(!lowerWins || higherWins, "seed: \(seed) iteration: \(iteration) local: \(local) lowerRemote: \(lowerRemote) higherRemote: \(higherRemote) lowerWins: \(lowerWins) higherWins: \(higherWins)")
    }
  }

  func testRemoteWinsTieGoesToRemote() {
    let seed: UInt64 = 0x5EED_0005
    var generator = SeededGenerator(seed: seed)
    for iteration in 0..<1_000 {
      let clock = generator.nextClock()
      XCTAssertTrue(SyncRules.remoteWins(localClock: clock, remoteClock: clock), "seed: \(seed) iteration: \(iteration) clock: \(clock)")
    }
  }

  func testRemoteWinsWithNilLocalIsAlwaysTrue() {
    let seed: UInt64 = 0x5EED_0006
    var generator = SeededGenerator(seed: seed)
    for iteration in 0..<1_000 {
      let remote = generator.nextClock()
      XCTAssertTrue(SyncRules.remoteWins(localClock: nil, remoteClock: remote), "seed: \(seed) iteration: \(iteration) remote: \(remote)")
    }
  }

  // Review hardening: correlated deltas kill a constant-true remoteWins
  // mutant, which the monotone/tie/nil properties above cannot.
  func testRemoteWinsFalseBelowAndTrueAtOrAboveLocal() {
    let seed: UInt64 = 0x5EED_0007
    var generator = SeededGenerator(seed: seed)
    for iteration in 0..<1_000 {
      let local = generator.nextClock()
      XCTAssertTrue(SyncRules.remoteWins(localClock: local, remoteClock: local), "seed: \(seed) iteration: \(iteration) local: \(local)")
      guard local > Int64.min else {
        XCTAssertTrue(SyncRules.remoteWins(localClock: local, remoteClock: Int64.max), "seed: \(seed) iteration: \(iteration) local: \(local)")
        continue
      }
      XCTAssertFalse(SyncRules.remoteWins(localClock: local, remoteClock: local - 1), "seed: \(seed) iteration: \(iteration) local: \(local) remote: \(local - 1)")
      guard local < Int64.max else { continue }
      XCTAssertTrue(SyncRules.remoteWins(localClock: local, remoteClock: local + 1), "seed: \(seed) iteration: \(iteration) local: \(local) remote: \(local + 1)")
    }
    XCTAssertFalse(SyncRules.remoteWins(localClock: Int64.max, remoteClock: Int64.max - 1))
    XCTAssertTrue(SyncRules.remoteWins(localClock: Int64.min, remoteClock: Int64.min))
  }

  // Deterministic boundary lattice, independent of generator seed luck:
  // independent inequalities rather than a restated formula.
  func testEditClockBoundaryLattice() {
    let values: [Int64] = [Int64.min, Int64.min + 1, -1, 0, 1, 500, Int64.max - 1, Int64.max]
    for previous in values {
      for now in values {
        let result = SyncRules.nextEditClock(previous: previous, now: now)
        XCTAssertGreaterThanOrEqual(result, now, "previous: \(previous) now: \(now) result: \(result)")
        if previous == Int64.max {
          XCTAssertEqual(result, Int64.max, "previous: \(previous) now: \(now)")
        } else {
          XCTAssertGreaterThan(result, previous, "previous: \(previous) now: \(now) result: \(result)")
        }
        if now > previous, previous != Int64.max, now != Int64.max {
          XCTAssertEqual(result, now, "previous: \(previous) now: \(now) result: \(result)")
        }
      }
      XCTAssertEqual(SyncRules.nextEditClock(previous: previous, now: previous), previous == Int64.max ? Int64.max : previous + 1, "previous: \(previous)")
    }
  }
}
