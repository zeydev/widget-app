import Foundation
import XCTest
@testable import UXKit

// Seeded generated tests. Every generator below is deterministic: fixed seed,
// SplitMix64, no third-party property-testing dependency. Failure messages
// carry the seed, iteration, and generated inputs so a failure reproduces.
// VERIFY: no Swift toolchain was available while writing this file; APIs were
// checked by reading RatingPrompt.swift, DataExport.swift, Feedback.swift,
// UXKitTests.swift, and PermissionTests.swift.

private let generatedTestSeed: UInt64 = 0x5548_4B49_545F_3236 // "UXKIT_26"
private let generatedDaySeconds = 86_400
private let generatedNow = Date(timeIntervalSince1970: 1_800_000_000)

private struct SeededGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func nextUInt64() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func nextInt(in range: ClosedRange<Int>) -> Int {
        precondition(range.lowerBound <= range.upperBound)
        let count = UInt64(range.upperBound - range.lowerBound + 1)
        return range.lowerBound + Int(nextUInt64() % count)
    }

    mutating func nextBool(percent: Int) -> Bool {
        nextInt(in: 0...99) < percent
    }

    mutating func pick<T>(_ values: [T]) -> T {
        precondition(!values.isEmpty)
        return values[nextInt(in: 0...(values.count - 1))]
    }
}

// MARK: - CSV helpers

/// What a standards-compliant CSV reader sees after DataExport escapes a
/// field: a leading formula-neutralizing apostrophe survives the round-trip,
/// quoting around commas, quotes, CR, and LF does not add characters.
///
/// The checks below are scalar-wise, matching the character sets written in
/// DataExport.csvEscape ("=+-@\t\r\n" and ",\"\n\r"). Character-wise checks
/// are not equivalent: "\r\n" is a single Character, so it does not match a
/// lone "\n" or "\r", and a lookup string ending in "\r\n" contains neither
/// a lone LF nor a lone CR as a Character. Fields whose only special
/// character is CRLF, or that start with a lone LF/CR, therefore expose any
/// Character-wise implementation as round-trip failures under this oracle.
private func expectedExportedCSVField(_ raw: String) -> String {
    var value = raw
    // "=+-@\t\r\n" as scalar values: = + - @ TAB CR LF
    if let first = value.unicodeScalars.first,
       [61, 43, 45, 64, 9, 13, 10].contains(first.value) {
        value = "'" + value
    }
    return value
}

private func expectedEscapedCSVField(_ raw: String) -> String {
    let value = expectedExportedCSVField(raw)
    // ",\"\n\r" as scalar values: comma, quote, LF, CR.
    let needsQuoting = value.unicodeScalars.contains {
        [44, 34, 10, 13].contains($0.value)
    }
    guard needsQuoting else { return value }
    return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
}

private let csvFragments: [String] = [
    "a", "Z", "0", " ", "hello", ";", ":", "'", "a\tb", "trail ", " lead",
    "\u{00E9}", "\u{4E2D}\u{6587}", "\u{1F680}", "e\u{0301}", "\u{00DF}",
    "\u{03A9}", ",", "\"", "\n", "\r\n", "\r", "\"\"", "x,y", "x\"y",
]

private func generatedCSVField(using gen: inout SeededGenerator,
                               forcingSpecial: String? = nil) -> String {
    var field = ""
    for _ in 0..<gen.nextInt(in: 0...5) {
        field += gen.pick(csvFragments)
    }
    if let forcingSpecial { field += forcingSpecial }
    if gen.nextBool(percent: 25) { field += gen.pick(csvFragments) }
    return field
}

/// Minimal RFC 4180 reader for DataExport.writeCSV output: BOM, CRLF row
/// endings, quoted fields, doubled quotes, and CR/LF inside quotes. It works
/// on Unicode scalars because "\r\n" is a single Character in Swift and a
/// Character-wise parser would mishandle embedded CRLF.
private func parseCSVExport(_ text: String) -> [[String]] {
    var scalars = Array(text.unicodeScalars)
    if scalars.first == "\u{FEFF}" { scalars.removeFirst() }

    var rows: [[String]] = []
    var row: [String] = []
    var field: [UnicodeScalar] = []
    var inQuotes = false
    var atFieldStart = true
    var i = 0

    while i < scalars.count {
        let scalar = scalars[i]
        if inQuotes {
            if scalar == "\"" {
                if i + 1 < scalars.count, scalars[i + 1] == "\"" {
                    field.append("\"")
                    i += 2
                } else {
                    inQuotes = false
                    atFieldStart = false
                    i += 1
                }
            } else {
                field.append(scalar)
                i += 1
            }
        } else if scalar == "\"", atFieldStart {
            inQuotes = true
            i += 1
        } else if scalar == "," {
            row.append(String(String.UnicodeScalarView(field)))
            field.removeAll(keepingCapacity: true)
            atFieldStart = true
            i += 1
        } else if scalar == "\r" {
            row.append(String(String.UnicodeScalarView(field)))
            field.removeAll(keepingCapacity: true)
            rows.append(row)
            row.removeAll(keepingCapacity: true)
            atFieldStart = true
            i += (i + 1 < scalars.count && scalars[i + 1] == "\n") ? 2 : 1
        } else if scalar == "\n" {
            row.append(String(String.UnicodeScalarView(field)))
            field.removeAll(keepingCapacity: true)
            rows.append(row)
            row.removeAll(keepingCapacity: true)
            atFieldStart = true
            i += 1
        } else {
            field.append(scalar)
            atFieldStart = false
            i += 1
        }
    }
    if !field.isEmpty || !row.isEmpty || !atFieldStart {
        row.append(String(String.UnicodeScalarView(field)))
        rows.append(row)
    }
    return rows
}

// MARK: - Feedback helpers

private let feedbackWhitespaceFragments: [String] = [" ", "\t", "\n", "\r", "\r\n", "  ", " \n\t "]

private func generatedWhitespace(using gen: inout SeededGenerator, maxFragments: Int) -> String {
    var result = ""
    for _ in 0..<gen.nextInt(in: 0...maxFragments) {
        result += gen.pick(feedbackWhitespaceFragments)
    }
    return result
}

private func expectedValidFeedbackBody(_ text: String) -> String? {
    let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
    return (1...5000).contains(body.unicodeScalars.count) ? body : nil
}

private func generatedValidFeedback(using gen: inout SeededGenerator) -> (text: String, trimmed: String) {
    let coreLength = gen.pick([1, 1, 2, 3, 17, 100, 4999, 5000])
    let core = String(repeating: gen.pick(["a", "b", "\u{00E9}"]), count: coreLength)
    let text = generatedWhitespace(using: &gen, maxFragments: 4) + core
        + generatedWhitespace(using: &gen, maxFragments: 4)
    return (text, core)
}

private func generatedInvalidFeedback(using gen: inout SeededGenerator, iteration: Int) -> String {
    if iteration % 2 == 0 {
        return generatedWhitespace(using: &gen, maxFragments: 8)
    }
    let coreLength = gen.pick([5001, 5002, 6000])
    return generatedWhitespace(using: &gen, maxFragments: 3)
        + String(repeating: "a", count: coreLength)
        + generatedWhitespace(using: &gen, maxFragments: 3)
}

private enum GeneratedTestError: Error { case boom }

private actor InsertRecorder {
    private(set) var bodies: [String] = []
    func record(_ body: String) { bodies.append(body) }
}

// MARK: - Rating eligibility

final class GeneratedRatingEligibilityTests: XCTestCase {
    private func makePolicy(minDays: Int, minBetween: Int, maxPerYear: Int) -> RatingPolicy {
        var policy = RatingPolicy()
        policy.minDaysSinceInstall = minDays
        policy.minDaysBetweenAsks = minBetween
        policy.maxAsksPerYear = maxPerYear
        return policy
    }

    private func makeState(installAgeSeconds: Int, launchCount: Int,
                           askAgeSeconds: [Int], askedVersions: Set<String>) -> RatingState {
        var state = RatingState(installedAt: generatedNow.addingTimeInterval(Double(-installAgeSeconds)))
        state.launchCount = launchCount
        state.askDates = askAgeSeconds.map { generatedNow.addingTimeInterval(Double(-$0)) }
        state.askedVersions = askedVersions
        return state
    }

    /// Independent oracle for the combined generated cases. The boundary
    /// tests below use hard-coded expectations; this oracle only checks that
    /// gates interact as documented when several are generated at once.
    private func expectedEligible(_ state: RatingState, policy: RatingPolicy,
                                  appVersion: String) -> Bool {
        if state.launchCount <= 1 { return false }
        if state.askedVersions.contains(appVersion) { return false }
        if generatedNow.timeIntervalSince(state.installedAt)
            < Double(policy.minDaysSinceInstall) * Double(generatedDaySeconds) { return false }
        if let last = state.askDates.max(),
           generatedNow.timeIntervalSince(last)
            < Double(policy.minDaysBetweenAsks) * Double(generatedDaySeconds) { return false }
        let yearAgo = generatedNow.addingTimeInterval(Double(-365 * generatedDaySeconds))
        return state.askDates.filter { $0 > yearAgo }.count < policy.maxAsksPerYear
    }

    func testGeneratedInstallWindowBoundaries() {
        let seed = generatedTestSeed &+ 1
        var gen = SeededGenerator(seed: seed)
        for iteration in 0..<128 {
            let minDays = gen.pick([0, 1, 3, 7, 14, 30])
            // Boundary delta, plus jitter that must not change the verdict
            // around delta == 0: eligibility starts exactly at minDays.
            let deltaSeconds = gen.pick([-2, -1, 0, 1, 2, -generatedDaySeconds, generatedDaySeconds])
                + gen.nextInt(in: -7200...7200)
            let installAgeSeconds = minDays * generatedDaySeconds + deltaSeconds
            let state = makeState(installAgeSeconds: installAgeSeconds, launchCount: 5,
                                  askAgeSeconds: [], askedVersions: [])
            let policy = makePolicy(minDays: minDays, minBetween: 120, maxPerYear: 3)
            XCTAssertEqual(
                RatingEligibility.isEligible(state, policy: policy, appVersion: "1.0", now: generatedNow),
                deltaSeconds >= 0,
                "seed=\(seed) iteration=\(iteration) minDays=\(minDays) deltaSeconds=\(deltaSeconds)")
        }
    }

    func testGeneratedLaunchCountNeverFirstSession() {
        let seed = generatedTestSeed &+ 2
        var gen = SeededGenerator(seed: seed)
        for iteration in 0..<128 {
            let launches = iteration % 3 == 0
                ? gen.pick([-1000, -1, 0, 1, 2, 3, 1000])
                : gen.nextInt(in: -5...20)
            let state = makeState(installAgeSeconds: 30 * generatedDaySeconds,
                                  launchCount: launches, askAgeSeconds: [], askedVersions: [])
            XCTAssertEqual(
                RatingEligibility.isEligible(state, appVersion: "1.0", now: generatedNow),
                launches >= 2,
                "seed=\(seed) iteration=\(iteration) launches=\(launches)")
        }
    }

    func testGeneratedCooldownBoundariesUseMostRecentAsk() {
        let seed = generatedTestSeed &+ 3
        var gen = SeededGenerator(seed: seed)
        for iteration in 0..<128 {
            let cooldownDays = gen.pick([0, 1, 7, 30, 120, 365])
            let deltaSeconds = gen.pick([-2, -1, 0, 1, 2, -generatedDaySeconds, generatedDaySeconds])
            let recentAskAge = cooldownDays * generatedDaySeconds + deltaSeconds
            var askAges = [recentAskAge]
            if gen.nextBool(percent: 50) {
                // An older ask must not loosen the cooldown: askDates.max() wins.
                askAges.append(recentAskAge + gen.nextInt(in: 1...400) * generatedDaySeconds)
            }
            if gen.nextBool(percent: 50) { askAges.reverse() }
            let state = makeState(installAgeSeconds: 800 * generatedDaySeconds, launchCount: 5,
                                  askAgeSeconds: askAges, askedVersions: [])
            // Yearly cap pushed out of the way so this isolates cooldown,
            // including delta < 0 with cooldownDays == 0 (a future ask).
            let policy = makePolicy(minDays: 7, minBetween: cooldownDays, maxPerYear: 1000)
            XCTAssertEqual(
                RatingEligibility.isEligible(state, policy: policy, appVersion: "1.1", now: generatedNow),
                deltaSeconds >= 0,
                "seed=\(seed) iteration=\(iteration) cooldownDays=\(cooldownDays) "
                    + "deltaSeconds=\(deltaSeconds) askAges=\(askAges)")
        }
    }

    func testGeneratedYearlyCapCountsOnlyAsksInsideYear() {
        let seed = generatedTestSeed &+ 4
        var gen = SeededGenerator(seed: seed)
        for iteration in 0..<128 {
            let cap = gen.pick([0, 1, 2, 3, 5, 100])
            let insideCount = gen.nextInt(in: 0...5)   // 364 days ago: counted
            let outsideCount = gen.nextInt(in: 0...3)  // 366 days ago: not counted
            var askAges = Array(repeating: 364 * generatedDaySeconds, count: insideCount)
                + Array(repeating: 366 * generatedDaySeconds, count: outsideCount)
            if gen.nextBool(percent: 50) { askAges.reverse() }
            let state = makeState(installAgeSeconds: 800 * generatedDaySeconds, launchCount: 5,
                                  askAgeSeconds: askAges, askedVersions: [])
            let policy = makePolicy(minDays: 7, minBetween: 0, maxPerYear: cap)
            XCTAssertEqual(
                RatingEligibility.isEligible(state, policy: policy, appVersion: "2.0", now: generatedNow),
                insideCount < cap,
                "seed=\(seed) iteration=\(iteration) cap=\(cap) inside=\(insideCount) outside=\(outsideCount)")
        }
    }

    func testGeneratedYearlyCapBoundaryIsStrictlyAfterYearAgo() {
        let seed = generatedTestSeed &+ 5
        for deltaSeconds in [-2, -1, 0, 1, 2, -generatedDaySeconds, generatedDaySeconds] {
            let askAge = 365 * generatedDaySeconds + deltaSeconds
            // Exactly 365 days ago is not `$0 > yearAgo`, so it frees a slot;
            // one second inside the year consumes it.
            for (askCount, cap) in [(1, 1), (2, 2)] {
                let state = makeState(installAgeSeconds: 800 * generatedDaySeconds, launchCount: 5,
                                      askAgeSeconds: Array(repeating: askAge, count: askCount),
                                      askedVersions: [])
                let policy = makePolicy(minDays: 7, minBetween: 0, maxPerYear: cap)
                XCTAssertEqual(
                    RatingEligibility.isEligible(state, policy: policy, appVersion: "2.0", now: generatedNow),
                    deltaSeconds >= 0,
                    "seed=\(seed) deltaSeconds=\(deltaSeconds) askCount=\(askCount) cap=\(cap)")
            }
        }
    }

    func testGeneratedOncePerVersion() {
        let seed = generatedTestSeed &+ 6
        var gen = SeededGenerator(seed: seed)
        let versions = ["1.0", "1.0.1", "2.0", "2026.12", "v-next", "\u{00E9}-1"]
        for iteration in 0..<96 {
            let appVersion = gen.pick(versions)
            let alreadyAsked = gen.nextBool(percent: 50)
            var askedVersions: Set<String> = alreadyAsked ? [appVersion] : []
            for version in versions {
                if version != appVersion && gen.nextBool(percent: 25) {
                    askedVersions.insert(version)
                }
            }
            let state = makeState(installAgeSeconds: 30 * generatedDaySeconds, launchCount: 5,
                                  askAgeSeconds: [], askedVersions: askedVersions)
            XCTAssertEqual(
                RatingEligibility.isEligible(state, appVersion: appVersion, now: generatedNow),
                !alreadyAsked,
                "seed=\(seed) iteration=\(iteration) appVersion=\(appVersion) asked=\(askedVersions)")
        }
    }

    func testGeneratedRatingEligibilityMatchesOracle() {
        let seed = generatedTestSeed &+ 7
        var gen = SeededGenerator(seed: seed)
        let versions = ["1.0", "1.1", "2.0", "2026.12"]
        for iteration in 0..<256 {
            let minDays = gen.pick([0, 1, 7, 30])
            let minBetween = gen.pick([0, 1, 30, 120, 365])
            let cap = gen.pick([0, 1, 2, 3, 10])
            let installAgeSeconds = minDays * generatedDaySeconds
                + gen.pick([-2, -1, 0, 1, 2])
                + gen.nextInt(in: -2...2) * generatedDaySeconds
                + gen.nextInt(in: -7200...7200)
            let launches = gen.nextInt(in: -2...6)
            let appVersion = gen.pick(versions)
            var askAges: [Int] = []
            for _ in 0..<gen.nextInt(in: 0...5) {
                let boundaryDays = gen.pick([minBetween, 365, minDays, 30])
                askAges.append(boundaryDays * generatedDaySeconds
                    + gen.pick([-2, -1, 0, 1, 2])
                    + gen.nextInt(in: -45...45) * generatedDaySeconds)
            }
            let containsVersion = gen.nextBool(percent: 40)
            var askedVersions: Set<String> = containsVersion ? [appVersion] : []
            for version in versions {
                if version != appVersion && gen.nextBool(percent: 25) {
                    askedVersions.insert(version)
                }
            }
            let policy = makePolicy(minDays: minDays, minBetween: minBetween, maxPerYear: cap)
            let state = makeState(installAgeSeconds: installAgeSeconds, launchCount: launches,
                                  askAgeSeconds: askAges, askedVersions: askedVersions)
            XCTAssertEqual(
                RatingEligibility.isEligible(state, policy: policy, appVersion: appVersion, now: generatedNow),
                expectedEligible(state, policy: policy, appVersion: appVersion),
                "seed=\(seed) iteration=\(iteration) minDays=\(minDays) minBetween=\(minBetween) cap=\(cap) "
                    + "installAge=\(installAgeSeconds) launches=\(launches) askAges=\(askAges) "
                    + "appVersion=\(appVersion) asked=\(askedVersions)")
        }
    }

    @MainActor
    func testGeneratedOwnerBindingKeepsRatingStateSeparate() throws {
        let seed = generatedTestSeed &+ 8
        var gen = SeededGenerator(seed: seed)
        // Cooldown 0 and a generous cap isolate owner binding from the other
        // gates; same-version checks then fail only because that owner asked.
        let policy = makePolicy(minDays: 7, minBetween: 0, maxPerYear: 3)
        for iteration in 0..<16 {
            let suiteName = "uxkit-generated-owner-\(iteration)-\(UUID().uuidString)"
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
            let ownerA = "a-\(iteration)-\(gen.nextInt(in: 0...999_999))"
            let ownerB = "b-\(iteration)-\(gen.nextInt(in: 0...999_999))"
            let version = "v\(gen.nextInt(in: 0...999))"
            let otherVersion = "other-\(iteration)"
            let aInstalled = generatedNow.addingTimeInterval(
                Double(-gen.nextInt(in: 30...90) * generatedDaySeconds))
            let aMoment = generatedNow.addingTimeInterval(
                Double(gen.nextInt(in: 0...30) * generatedDaySeconds))
            let day = Double(generatedDaySeconds)
            let prompt = RatingPrompt(ownerId: ownerA, policy: policy, defaults: defaults)
            let context = "seed=\(seed) iteration=\(iteration) ownerA=\(ownerA) ownerB=\(ownerB) version=\(version)"

            prompt.recordLaunch(now: aInstalled)
            prompt.recordLaunch(now: aInstalled.addingTimeInterval(day))
            XCTAssertTrue(prompt.positiveMoment(appVersion: version, now: aMoment), context)
            XCTAssertFalse(prompt.positiveMoment(appVersion: version, now: aMoment), context)

            prompt.ownerChanged(ownerB)
            XCTAssertFalse(prompt.positiveMoment(appVersion: version, now: aMoment), context)
            prompt.recordLaunch(now: aMoment)
            prompt.recordLaunch(now: aMoment.addingTimeInterval(day))
            XCTAssertFalse(prompt.positiveMoment(appVersion: version, now: aMoment.addingTimeInterval(6 * day)), context)
            // Same version string succeeds for B: askedVersions, install
            // date, and launch count are all B's own.
            XCTAssertTrue(prompt.positiveMoment(appVersion: version, now: aMoment.addingTimeInterval(7 * day)), context)
            XCTAssertFalse(prompt.positiveMoment(appVersion: version, now: aMoment.addingTimeInterval(7 * day)), context)

            prompt.ownerChanged(ownerA)
            XCTAssertFalse(prompt.positiveMoment(appVersion: version, now: aMoment.addingTimeInterval(7 * day)), context)
            XCTAssertTrue(prompt.positiveMoment(appVersion: otherVersion, now: aMoment.addingTimeInterval(7 * day)), context)

            // VERIFY: nil maps to the "guest" key in RatingPrompt.key, so it
            // must behave as a third, independent owner.
            prompt.ownerChanged(nil)
            XCTAssertFalse(prompt.positiveMoment(appVersion: version, now: aMoment.addingTimeInterval(7 * day)), context)
            prompt.recordLaunch(now: aMoment.addingTimeInterval(7 * day))
            prompt.recordLaunch(now: aMoment.addingTimeInterval(8 * day))
            XCTAssertTrue(prompt.positiveMoment(appVersion: version, now: aMoment.addingTimeInterval(14 * day)), context)

            defaults.removePersistentDomain(forName: suiteName)
        }
    }
}

// MARK: - CSV export

final class GeneratedCSVExportTests: XCTestCase {
    func testGeneratedCSVEscapeMatchesFormulaAndQuotingRules() {
        let seed = generatedTestSeed &+ 16
        var gen = SeededGenerator(seed: seed)
        let specials = [",", "\"", "\n", "\r\n", "\r", "=SUM(A1)", "@x", "\tcell", "\u{00E9},\"x\"\n"]
        for iteration in 0..<128 {
            let field = generatedCSVField(using: &gen, forcingSpecial: specials[iteration % specials.count])
            XCTAssertEqual(DataExport.csvEscape(field), expectedEscapedCSVField(field),
                           "seed=\(seed) iteration=\(iteration) field=\(String(reflecting: field))")
        }
    }

    func testGeneratedCSVExplicitCasesRoundTrip() throws {
        let seed = generatedTestSeed &+ 17
        let cases: [(raw: String, exported: String)] = [
            ("plain", "plain"),
            ("a,b", "a,b"),
            ("a\"b", "a\"b"),
            ("a\nb", "a\nb"),
            ("a\r\nb", "a\r\nb"),
            ("a\rb", "a\rb"),
            ("\u{00E9},\u{1F680}\"x\"", "\u{00E9},\u{1F680}\"x\""),
            ("=SUM(A1:A2)", "'=SUM(A1:A2)"),
            ("+1+1", "'+1+1"),
            ("-2+3", "'-2+3"),
            ("@SUM(1)", "'@SUM(1)"),
            ("\t=1", "'\t=1"),
            ("\n=1", "'\n=1"),
            ("\"quoted,\"", "\"quoted,\""),
            ("", ""),
            (",", ","),
            ("\"", "\""),
            ("  spaces  ", "  spaces  "),
        ]
        for (index, testCase) in cases.enumerated() {
            let name = "uxkit-generated-explicit-\(seed)-\(index)"
            let url = try DataExport.writeCSV(header: ["case"], rows: [[testCase.raw]], name: name)
            let data = try Data(contentsOf: url)
            try? FileManager.default.removeItem(at: url)
            let text = String(decoding: data, as: UTF8.self)
            XCTAssertEqual([UInt8](data.prefix(3)), [0xEF, 0xBB, 0xBF],
                           "seed=\(seed) index=\(index) raw=\(String(reflecting: testCase.raw))")
            XCTAssertTrue(text.hasSuffix("\r\n"),
                          "seed=\(seed) index=\(index) raw=\(String(reflecting: testCase.raw))")
            XCTAssertEqual(parseCSVExport(text), [["case"], [testCase.exported]],
                           "seed=\(seed) index=\(index) raw=\(String(reflecting: testCase.raw))")
        }
    }

    func testGeneratedCSVRoundTripThroughWriteCSV() throws {
        let seed = generatedTestSeed &+ 18
        var gen = SeededGenerator(seed: seed)
        let specials = [",", "\"", "\n", "\r\n", "\r", "\"\"", "e\u{0301},\"", "\u{4E2D}\u{6587}\n"]
        for iteration in 0..<96 {
            var header: [String] = []
            for fieldIndex in 0..<gen.nextInt(in: 1...4) {
                header.append(generatedCSVField(
                    using: &gen,
                    forcingSpecial: specials[(iteration + fieldIndex) % specials.count]))
            }
            var rows: [[String]] = []
            for rowIndex in 0..<gen.nextInt(in: 0...4) {
                var row: [String] = []
                for fieldIndex in 0..<gen.nextInt(in: 1...4) {
                    row.append(generatedCSVField(
                        using: &gen,
                        forcingSpecial: specials[(iteration + rowIndex + fieldIndex) % specials.count]))
                }
                rows.append(row)
            }
            let name = "uxkit-generated-csv-\(seed)-\(iteration)"
            let url = try DataExport.writeCSV(header: header, rows: rows, name: name)
            let data = try Data(contentsOf: url)
            try? FileManager.default.removeItem(at: url)
            let text = String(decoding: data, as: UTF8.self)
            let expected = ([header] + rows).map { $0.map(expectedExportedCSVField) }
            XCTAssertEqual([UInt8](data.prefix(3)), [0xEF, 0xBB, 0xBF],
                           "seed=\(seed) iteration=\(iteration)")
            XCTAssertEqual(parseCSVExport(text), expected,
                           "seed=\(seed) iteration=\(iteration) header=\(header) rows=\(rows)")
        }
    }
}

// MARK: - Feedback

final class GeneratedFeedbackTests: XCTestCase {
    func testGeneratedFeedbackWhitespaceOnlyIsInvalid() {
        let seed = generatedTestSeed &+ 24
        var gen = SeededGenerator(seed: seed)
        for iteration in 0..<96 {
            let text = generatedWhitespace(using: &gen, maxFragments: 12)
            XCTAssertNil(FeedbackBody.valid(text),
                         "seed=\(seed) iteration=\(iteration) text=\(String(reflecting: text))")
        }
        XCTAssertNil(FeedbackBody.valid(""))
    }

    func testGeneratedFeedbackTrimsPaddingAndPreservesInternalWhitespace() {
        let seed = generatedTestSeed &+ 25
        var gen = SeededGenerator(seed: seed)
        let internalFragments = [" ", "\t", "\n", "\r\n", " word ", "\u{00E9}"]
        for iteration in 0..<96 {
            var core = gen.pick(["a", "hi", "\u{00E9}", "\u{1F680}"])
            for _ in 0..<gen.nextInt(in: 0...4) {
                core += gen.pick(internalFragments)
            }
            core += gen.pick(["z", "0", "\u{4E2D}", "!"])
            let text = generatedWhitespace(using: &gen, maxFragments: 4) + core
                + generatedWhitespace(using: &gen, maxFragments: 4)
            XCTAssertEqual(FeedbackBody.valid(text), core,
                           "seed=\(seed) iteration=\(iteration) text=\(String(reflecting: text))")
            XCTAssertEqual(FeedbackBody.valid(text), expectedValidFeedbackBody(text),
                           "seed=\(seed) iteration=\(iteration)")
        }
        for (input, expected) in [("a\n\nb", "a\n\nb"), ("a \t b", "a \t b"),
                                  ("a\r\nb", "a\r\nb"), ("  a\n b  ", "a\n b")] {
            XCTAssertEqual(FeedbackBody.valid(input), expected,
                           "seed=\(seed) input=\(String(reflecting: input))")
        }
    }

    func testGeneratedFeedbackLengthBoundariesCountUnicodeScalars() {
        let seed = generatedTestSeed &+ 26
        XCTAssertEqual(FeedbackBody.maxLength, 5000)
        // (unit, Unicode scalars per unit). Decomposed e-acute and the ZWJ
        // family emoji distinguish scalar counting from Character counting.
        let units: [(name: String, unit: String, scalarsPerUnit: Int)] = [
            ("ascii", "a", 1),
            ("composed-e-acute", "\u{00E9}", 1),
            ("decomposed-e-acute", "e\u{0301}", 2),
            ("rocket", "\u{1F680}", 1),
            ("family-zwj", "\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}", 5),
        ]
        for unit in units {
            let baseRepeats = 5000 / unit.scalarsPerUnit
            for deltaRepeats in [-2, -1, 0, 1, 2] {
                let repeats = baseRepeats + deltaRepeats
                let scalarCount = repeats * unit.scalarsPerUnit
                let core = String(repeating: unit.unit, count: repeats)
                let expected: String? = (1...5000).contains(scalarCount) ? core : nil
                let context = "seed=\(seed) unit=\(unit.name) repeats=\(repeats) scalars=\(scalarCount)"
                XCTAssertEqual(FeedbackBody.valid(core), expected, context)
                // Padding is trimmed before counting, so it changes neither
                // the verdict nor the returned body.
                XCTAssertEqual(FeedbackBody.valid(" \n\t" + core + "\r\n "), expected, context)
            }
        }
        // Hard anchors for scalar semantics.
        XCTAssertEqual(FeedbackBody.valid(String(repeating: "e\u{0301}", count: 2500))?.unicodeScalars.count, 5000)
        XCTAssertNil(FeedbackBody.valid(String(repeating: "e\u{0301}", count: 2501)))
        XCTAssertNil(FeedbackBody.valid(String(repeating: "a", count: 5001)))
    }

    func testGeneratedFeedbackLengthNearBoundaryWithGeneratedPadding() {
        let seed = generatedTestSeed &+ 27
        var gen = SeededGenerator(seed: seed)
        let units = ["a", "\u{00E9}", "e\u{0301}", "\u{1F680}"]
        for iteration in 0..<64 {
            let unit = gen.pick(units)
            let unitScalars = unit.unicodeScalars.count
            let repeats = max(0, 5000 / unitScalars + gen.nextInt(in: -3...3))
            let core = String(repeating: unit, count: repeats)
            let text = generatedWhitespace(using: &gen, maxFragments: 3) + core
                + generatedWhitespace(using: &gen, maxFragments: 3)
            let scalarCount = repeats * unitScalars
            let expected: String? = (1...5000).contains(scalarCount) ? core : nil
            XCTAssertEqual(FeedbackBody.valid(text), expected,
                           "seed=\(seed) iteration=\(iteration) unitScalars=\(unitScalars) "
                               + "repeats=\(repeats) scalars=\(scalarCount)")
        }
    }

    @MainActor
    func testGeneratedSignedOutAndInvalidFeedbackNeverInsert() async {
        let seed = generatedTestSeed &+ 28
        var gen = SeededGenerator(seed: seed)
        for iteration in 0..<96 {
            let mode = iteration % 4
            let input: String
            let expectedTrimmed: String?
            let expectedError: FeedbackError?
            switch mode {
            case 0: // signed out, valid body: signedOut wins, no insert
                let generated = generatedValidFeedback(using: &gen)
                input = generated.text; expectedTrimmed = generated.trimmed; expectedError = .signedOut
            case 1: // signed out, invalid body: signedOut is checked first
                input = generatedInvalidFeedback(using: &gen, iteration: iteration)
                expectedTrimmed = nil; expectedError = .signedOut
            case 2: // signed in, invalid body
                input = generatedInvalidFeedback(using: &gen, iteration: iteration)
                expectedTrimmed = nil; expectedError = .invalid
            default: // signed in, valid body: control case, inserts trimmed body once
                let generated = generatedValidFeedback(using: &gen)
                input = generated.text; expectedTrimmed = generated.trimmed; expectedError = nil
            }

            let recorder = InsertRecorder()
            let client: FeedbackClient
            if mode == 0 || mode == 1 {
                client = FeedbackClient(userId: { nil }) { body in await recorder.record(body) }
            } else {
                client = FeedbackClient(userId: { "generated-user" }) { body in await recorder.record(body) }
            }

            let context = "seed=\(seed) iteration=\(iteration) mode=\(mode) "
                + "inputScalars=\(input.unicodeScalars.count)"
            do {
                try await client.submit(input)
                if let expectedError {
                    XCTFail("expected \(expectedError): \(context)")
                }
            } catch let error as FeedbackError {
                XCTAssertEqual(error as FeedbackError?, expectedError, context)
            } catch {
                XCTFail("unexpected error type \(error): \(context)")
            }

            let inserted = await recorder.bodies
            if let expectedTrimmed {
                if expectedError == nil {
                    XCTAssertEqual(inserted, [expectedTrimmed], context)
                } else {
                    XCTAssertTrue(inserted.isEmpty, "\(context) inserted=\(inserted)")
                }
            } else {
                XCTAssertTrue(inserted.isEmpty, "\(context) inserted=\(inserted)")
            }
        }
    }

    @MainActor
    func testGeneratedInsertFailureMapsToRetryAndRecordsTrimmedBody() async {
        let seed = generatedTestSeed &+ 29
        var gen = SeededGenerator(seed: seed)
        for iteration in 0..<24 {
            let generated = generatedValidFeedback(using: &gen)
            let recorder = InsertRecorder()
            let client = FeedbackClient(userId: { "generated-user" }) { body in
                await recorder.record(body)
                throw GeneratedTestError.boom
            }
            do {
                try await client.submit(generated.text)
                XCTFail("seed=\(seed) iteration=\(iteration) expected retry")
            } catch let error as FeedbackError {
                XCTAssertEqual(error, .retry, "seed=\(seed) iteration=\(iteration)")
            } catch {
                XCTFail("unexpected error type \(error) seed=\(seed) iteration=\(iteration)")
            }
            let recordedBodies = await recorder.bodies
            XCTAssertEqual(recordedBodies, [generated.trimmed],
                           "seed=\(seed) iteration=\(iteration)")
        }
    }
}
