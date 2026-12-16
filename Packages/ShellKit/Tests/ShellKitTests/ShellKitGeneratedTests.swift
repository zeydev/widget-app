import Foundation
import XCTest
@testable import ShellKit

// Seeded generated tests for ShellKit. These complement the hand-written cases
// in ShellKitTests.swift: a tiny SplitMix64 generator produces deterministic
// version strings and URLs, and the per-test category cycles guarantee the
// edge cases (empty, absent, older, equal, newer) appear even if the random
// stream would miss them. Every assertion message carries the seed, iteration,
// and generated input so a failure can be replayed exactly. No new dependencies.

private struct ShellKitSeededGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func nextInt(upperBound: Int) -> Int {
        guard upperBound > 0 else { return 0 }
        return Int(next() % UInt64(upperBound))
    }

    mutating func pick<T>(_ values: [T]) -> T {
        values[nextInt(upperBound: values.count)]
    }

    mutating func mixedCase(_ value: String) -> String {
        var result = ""
        for character in value {
            let upper = (next() & 1) == 1
            result += upper ? String(character).uppercased() : String(character).lowercased()
        }
        return result
    }

    mutating func token() -> String {
        let alphabet = Array("abcdefghijklmnopqrstuvwxyz0123456789")
        var result = ""
        let length = 1 + nextInt(upperBound: 8)
        for _ in 0..<length {
            result += String(alphabet[nextInt(upperBound: alphabet.count)])
        }
        return result
    }

    /// Non-empty dotted numeric version, occasionally "v"-prefixed.
    mutating func versionString() -> String {
        var parts: [String] = []
        let count = 1 + nextInt(upperBound: 3)
        for _ in 0..<count {
            parts.append(String(nextInt(upperBound: 100)))
        }
        var result = parts.joined(separator: ".")
        if (next() & 1) == 1 {
            result = "v" + result
        }
        return result
    }

    /// Optional port, path, query, and fragment, in URL order. Tokens use only
    /// letters and digits so generated strings stay valid URLs.
    /// VERIFY: assumes `URL.host` excludes the port (Foundation documented
    /// behaviour); these tests pin that assumption if it ever changes.
    mutating func urlDecoration() -> String {
        var result = ""
        if (next() & 1) == 1 {
            result += ":\(1 + nextInt(upperBound: 65_535))"
        }
        if (next() & 1) == 1 {
            result += "/\(token())"
        }
        if (next() & 1) == 1 {
            result += "?src=\(token())"
        }
        if (next() & 1) == 1 {
            result += "#\(token())"
        }
        return result
    }
}

private func shellKitGeneratedURLString(
    scheme: String,
    host: String,
    generator: inout ShellKitSeededGenerator
) -> String {
    let casedScheme = generator.mixedCase(scheme)
    let casedHost = generator.mixedCase(host)
    let decoration = generator.urlDecoration()
    return "\(casedScheme)://\(casedHost)\(decoration)"
}

final class ShellKitGeneratedConsentTests: XCTestCase {
    private let suite = "ShellKitGeneratedTests.consent"
    // ConsentGate.key is private; the existing tests use this literal too.
    private let storedKey = "legalConsentVersion"
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        defaults = nil
        super.tearDown()
    }

    func testGeneratedStoredVersionsCountOnlyWhenEqualToCurrentVersion() {
        let seed: UInt64 = 0x5EED_C001
        var generator = ShellKitSeededGenerator(seed: seed)
        let current = ConsentGate.version
        // VERIFY: older/newer labels assume the current version stays a plain
        // integer ("1" today). The expected-hasAccepted assertion below is
        // exact string equality and does not depend on that assumption.
        let currentNumeric = Int(current) ?? 1

        for iteration in 0..<128 {
            let stored: String?
            let category: String
            switch iteration % 10 {
            case 0:
                stored = nil
                category = "absent"
            case 1:
                stored = ""
                category = "empty"
            case 2:
                stored = current
                category = "equal"
            case 3:
                stored = String(max(0, currentNumeric - 1 - generator.nextInt(upperBound: 2)))
                category = "older numeric"
            case 4:
                stored = String(currentNumeric + 1 + generator.nextInt(upperBound: 100))
                category = "newer numeric"
            case 5:
                stored = " " + current
                category = "leading-space equal"
            case 6:
                stored = current + " "
                category = "trailing-space equal"
            case 7:
                stored = "0" + current
                category = "leading-zero equal"
            case 8:
                stored = current + ".0"
                category = "dotted equal prefix"
            default:
                stored = String(generator.nextInt(upperBound: 1000))
                category = "generated numeric"
            }

            defaults.removeObject(forKey: storedKey)
            if let storedValue = stored {
                defaults.set(storedValue, forKey: storedKey)
            }

            let expected = stored == current
            XCTAssertEqual(
                ConsentGate(defaults: defaults).hasAccepted,
                expected,
                "seed=\(seed) iteration=\(iteration) category=\(category) stored=\(String(describing: stored)) current=\(current)"
            )
        }
    }

    func testGeneratedResetClearsAnyStoredVersionAndAcceptCanFollow() {
        let seed: UInt64 = 0x5EED_C002
        var generator = ShellKitSeededGenerator(seed: seed)

        for iteration in 0..<96 {
            let stored: String
            if iteration % 3 == 0 {
                stored = ConsentGate.version
            } else if iteration % 3 == 1 {
                stored = generator.versionString()
            } else {
                stored = String(generator.nextInt(upperBound: 1000))
            }

            defaults.removeObject(forKey: storedKey)
            defaults.set(stored, forKey: storedKey)

            let gate = ConsentGate(defaults: defaults)
            gate.reset()
            XCTAssertFalse(
                gate.hasAccepted,
                "seed=\(seed) iteration=\(iteration) stored before reset=\(stored.debugDescription)"
            )
            XCTAssertNil(
                defaults.string(forKey: storedKey),
                "seed=\(seed) iteration=\(iteration) stored before reset=\(stored.debugDescription)"
            )

            gate.reset()
            XCTAssertFalse(
                gate.hasAccepted,
                "seed=\(seed) iteration=\(iteration) second reset stored before=\(stored.debugDescription)"
            )

            gate.accept()
            XCTAssertTrue(
                gate.hasAccepted,
                "seed=\(seed) iteration=\(iteration) accept after reset stored before=\(stored.debugDescription)"
            )

            gate.reset()
            XCTAssertFalse(
                gate.hasAccepted,
                "seed=\(seed) iteration=\(iteration) reset after re-accept stored before=\(stored.debugDescription)"
            )
        }
    }
}

final class ShellKitGeneratedWhatsNewTests: XCTestCase {
    private let suite = "ShellKitGeneratedTests.whatsnew"
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        defaults = nil
        super.tearDown()
    }

    func testGeneratedSeenVsCurrentVersionMatrix() {
        let seed: UInt64 = 0x5EED_C003
        var generator = ShellKitSeededGenerator(seed: seed)

        for iteration in 0..<128 {
            defaults.removeObject(forKey: WhatsNewGate.key)

            let current: String
            let category: String
            let expected: Bool
            var seenDescription = "absent"

            switch iteration % 8 {
            case 0:
                current = generator.versionString()
                category = "absent seen, non-empty current (first launch)"
                expected = false
            case 1:
                current = ""
                category = "absent seen, empty current"
                expected = false
            case 2:
                current = generator.versionString()
                WhatsNewGate.markSeen(current, defaults: defaults)
                category = "equal non-empty seen and current"
                expected = false
                seenDescription = current
            case 3:
                let magnitude = generator.nextInt(upperBound: 50)
                let seen = "1.\(magnitude)"
                current = "1.\(magnitude + 1)"
                WhatsNewGate.markSeen(seen, defaults: defaults)
                category = "seen older than current"
                expected = true
                seenDescription = seen
            case 4:
                let magnitude = generator.nextInt(upperBound: 50)
                let seen = "1.\(magnitude + 1)"
                current = "1.\(magnitude)"
                WhatsNewGate.markSeen(seen, defaults: defaults)
                category = "seen newer than current (inequality, not ordering)"
                expected = true
                seenDescription = seen
            case 5:
                let seen = generator.versionString()
                current = ""
                WhatsNewGate.markSeen(seen, defaults: defaults)
                category = "non-empty seen, empty current"
                expected = false
                seenDescription = seen
            case 6:
                // VERIFY: relies on UserDefaults storing and returning "" for a
                // stored empty string, as WhatsNewGate.reset() already assumes.
                defaults.set("", forKey: WhatsNewGate.key)
                current = generator.versionString()
                category = "empty stored seen, non-empty current"
                expected = true
                seenDescription = ""
            default:
                defaults.set("", forKey: WhatsNewGate.key)
                current = ""
                category = "empty stored seen, empty current"
                expected = false
                seenDescription = ""
            }

            XCTAssertEqual(
                WhatsNewGate.shouldShow(current: current, defaults: defaults),
                expected,
                "seed=\(seed) iteration=\(iteration) category=\(category) seen=\(seenDescription.debugDescription) storedSeen=\(String(describing: defaults.string(forKey: WhatsNewGate.key))) current=\(current.debugDescription)"
            )
        }
    }

    func testGeneratedResetStoresEmptyAndReplaysGeneratedNonEmptyVersions() {
        let seed: UInt64 = 0x5EED_C004
        var generator = ShellKitSeededGenerator(seed: seed)

        for iteration in 0..<96 {
            let current = generator.versionString()
            defaults.removeObject(forKey: WhatsNewGate.key)
            if iteration % 2 == 0 {
                let prior = generator.versionString()
                WhatsNewGate.markSeen(prior, defaults: defaults)
            }

            WhatsNewGate.reset(defaults: defaults)
            XCTAssertEqual(
                defaults.string(forKey: WhatsNewGate.key),
                "",
                "seed=\(seed) iteration=\(iteration) current=\(current.debugDescription)"
            )
            XCTAssertTrue(
                WhatsNewGate.shouldShow(current: current, defaults: defaults),
                "seed=\(seed) iteration=\(iteration) current=\(current.debugDescription)"
            )
            XCTAssertFalse(
                WhatsNewGate.shouldShow(current: "", defaults: defaults),
                "seed=\(seed) iteration=\(iteration) current=\(current.debugDescription)"
            )

            WhatsNewGate.markSeen(current, defaults: defaults)
            XCTAssertFalse(
                WhatsNewGate.shouldShow(current: current, defaults: defaults),
                "seed=\(seed) iteration=\(iteration) current=\(current.debugDescription)"
            )

            WhatsNewGate.reset(defaults: defaults)
            XCTAssertTrue(
                WhatsNewGate.shouldShow(current: current, defaults: defaults),
                "seed=\(seed) iteration=\(iteration) second reset current=\(current.debugDescription)"
            )
        }
    }

    func testGeneratedMarkSeenEmptyIsNoOpAndNonEmptyStoresExactly() {
        let seed: UInt64 = 0x5EED_C005
        var generator = ShellKitSeededGenerator(seed: seed)

        for iteration in 0..<96 {
            defaults.removeObject(forKey: WhatsNewGate.key)

            let prior: String?
            switch iteration % 3 {
            case 0:
                prior = nil
            case 1:
                defaults.set("", forKey: WhatsNewGate.key)
                prior = ""
            default:
                let generatedPrior = generator.versionString()
                WhatsNewGate.markSeen(generatedPrior, defaults: defaults)
                prior = generatedPrior
            }

            let before = defaults.string(forKey: WhatsNewGate.key)
            XCTAssertEqual(
                before,
                prior,
                "seed=\(seed) iteration=\(iteration) setup prior=\(String(describing: prior))"
            )

            WhatsNewGate.markSeen("", defaults: defaults)
            XCTAssertEqual(
                defaults.string(forKey: WhatsNewGate.key),
                before,
                "seed=\(seed) iteration=\(iteration) markSeen empty changed stored prior=\(String(describing: prior))"
            )

            let current = generator.versionString()
            let expectedShown = before != nil && before != current
            XCTAssertEqual(
                WhatsNewGate.shouldShow(current: current, defaults: defaults),
                expectedShown,
                "seed=\(seed) iteration=\(iteration) prior=\(String(describing: prior)) current=\(current.debugDescription)"
            )

            WhatsNewGate.markSeen(current, defaults: defaults)
            XCTAssertEqual(
                defaults.string(forKey: WhatsNewGate.key),
                current,
                "seed=\(seed) iteration=\(iteration) current=\(current.debugDescription)"
            )
            XCTAssertFalse(
                WhatsNewGate.shouldShow(current: current, defaults: defaults),
                "seed=\(seed) iteration=\(iteration) current=\(current.debugDescription)"
            )
            XCTAssertTrue(
                WhatsNewGate.shouldShow(current: current + ".next", defaults: defaults),
                "seed=\(seed) iteration=\(iteration) current=\(current.debugDescription)"
            )
        }
    }
}

@MainActor
final class ShellKitGeneratedRouterTests: XCTestCase {
    private func makeStartedRouter(tab: Int, showsPaywall: Bool) -> Router {
        let router = Router()
        router.tab = tab
        router.showsPaywall = showsPaywall
        return router
    }

    func testGeneratedWidgetLinkAndPaywallAliasesHandleDecoratedURLs() {
        let seed: UInt64 = 0x5EED_C006
        var generator = ShellKitSeededGenerator(seed: seed)

        for iteration in 0..<96 {
            let host: String
            let expectedRoute: AppRoute
            switch iteration % 3 {
            case 0:
                host = "library"
                expectedRoute = .library
            case 1:
                host = "paywall"
                expectedRoute = .paywall
            default:
                host = "premium"
                expectedRoute = .paywall
            }

            let schemeArgument = generator.mixedCase("sill")
            let urlString = shellKitGeneratedURLString(scheme: "sill", host: host, generator: &generator)
            guard let url = URL(string: urlString) else {
                XCTFail("seed=\(seed) iteration=\(iteration) host=\(host) invalid generated URL \(urlString)")
                continue
            }

            XCTAssertEqual(
                Router.route(for: url, scheme: schemeArgument),
                expectedRoute,
                "seed=\(seed) iteration=\(iteration) host=\(host) schemeArgument=\(schemeArgument.debugDescription) url=\(urlString)"
            )

            let startingTab = generator.nextInt(upperBound: 4)
            let startingPaywall = (generator.next() & 1) == 1
            let router = makeStartedRouter(tab: startingTab, showsPaywall: startingPaywall)
            let handled = router.handle(url, scheme: schemeArgument)
            let expectedTab = expectedRoute == .library ? 0 : startingTab
            let expectedPaywall = expectedRoute == .paywall ? true : startingPaywall

            XCTAssertTrue(
                handled,
                "seed=\(seed) iteration=\(iteration) host=\(host) schemeArgument=\(schemeArgument.debugDescription) url=\(urlString)"
            )
            XCTAssertEqual(
                router.tab,
                expectedTab,
                "seed=\(seed) iteration=\(iteration) host=\(host) startingTab=\(startingTab) url=\(urlString)"
            )
            XCTAssertEqual(
                router.showsPaywall,
                expectedPaywall,
                "seed=\(seed) iteration=\(iteration) host=\(host) startingPaywall=\(startingPaywall) url=\(urlString)"
            )
        }
    }

    func testGeneratedAuthCallbackURLsAreNeverRoutesAndNeverChangeState() {
        let seed: UInt64 = 0x5EED_C007
        var generator = ShellKitSeededGenerator(seed: seed)

        for iteration in 0..<96 {
            let hostBase = generator.pick(["auth", "callback", "login", "oauth", "auth-callback"])
            let path = generator.pick(["", "/callback", "/auth/callback", "/token", "/callback/extra"])
            let codeToken = generator.token()
            let stateToken = generator.token()
            let query = generator.pick([
                "",
                "?code=\(codeToken)",
                "?code=\(codeToken)&state=\(stateToken)"
            ])
            let fragmentToken = generator.token()
            let fragment = generator.pick(["", "#\(fragmentToken)"])

            var portPart = ""
            if (generator.next() & 1) == 1 {
                portPart = ":\(1 + generator.nextInt(upperBound: 65_535))"
            }

            let casedScheme = generator.mixedCase("sill")
            let casedHost = generator.mixedCase(hostBase)
            let schemeArgument = generator.mixedCase("sill")
            let urlString: String
            if iteration == 0 {
                urlString = "sill://auth/callback?code=one"
            } else {
                urlString = "\(casedScheme)://\(casedHost)\(portPart)\(path)\(query)\(fragment)"
            }

            guard let url = URL(string: urlString) else {
                XCTFail("seed=\(seed) iteration=\(iteration) host=\(hostBase) invalid generated URL \(urlString)")
                continue
            }

            XCTAssertNil(
                Router.route(for: url, scheme: schemeArgument),
                "seed=\(seed) iteration=\(iteration) host=\(hostBase) schemeArgument=\(schemeArgument.debugDescription) url=\(urlString)"
            )

            let startingTab = generator.nextInt(upperBound: 4)
            let startingPaywall = (generator.next() & 1) == 1
            let router = makeStartedRouter(tab: startingTab, showsPaywall: startingPaywall)
            let handled = router.handle(url, scheme: schemeArgument)

            XCTAssertFalse(
                handled,
                "seed=\(seed) iteration=\(iteration) host=\(hostBase) schemeArgument=\(schemeArgument.debugDescription) url=\(urlString)"
            )
            XCTAssertEqual(
                router.tab,
                startingTab,
                "seed=\(seed) iteration=\(iteration) host=\(hostBase) url=\(urlString)"
            )
            XCTAssertEqual(
                router.showsPaywall,
                startingPaywall,
                "seed=\(seed) iteration=\(iteration) host=\(hostBase) url=\(urlString)"
            )
        }
    }

    func testGeneratedWrongSchemeURLsAreNeverRoutesAndNeverChangeState() {
        let seed: UInt64 = 0x5EED_C008
        var generator = ShellKitSeededGenerator(seed: seed)

        for iteration in 0..<96 {
            let urlString: String
            let schemeArgument: String
            let modeDescription: String

            switch iteration % 4 {
            case 0:
                let wrongBase = generator.pick(["other", "https", "http", "sill2", "widget", "sill-widget"])
                let hostBase = generator.pick(["library", "paywall", "premium", "auth"])
                urlString = shellKitGeneratedURLString(scheme: wrongBase, host: hostBase, generator: &generator)
                schemeArgument = generator.mixedCase("sill")
                modeDescription = "wrong URL scheme, correct scheme argument"
            case 1:
                let hostBase = generator.pick(["library", "paywall", "premium", "auth"])
                urlString = shellKitGeneratedURLString(scheme: "sill", host: hostBase, generator: &generator)
                let wrongArgumentBase = generator.pick(["other", "https", "sill2", "widget"])
                schemeArgument = generator.mixedCase(wrongArgumentBase)
                modeDescription = "correct URL scheme, wrong scheme argument"
            case 2:
                let hostBase = generator.pick(["library", "paywall", "premium"])
                urlString = shellKitGeneratedURLString(scheme: "sill", host: hostBase, generator: &generator)
                schemeArgument = ""
                modeDescription = "correct URL scheme, empty scheme argument"
            case 3:
                let hostBase = generator.pick(["library", "paywall", "premium"])
                urlString = shellKitGeneratedURLString(scheme: "sill", host: hostBase, generator: &generator)
                schemeArgument = generator.pick([" sill", "sill ", " sill "])
                modeDescription = "correct URL scheme, padded scheme argument"
            default:
                urlString = "other://paywall"
                schemeArgument = "sill"
                modeDescription = "unreachable default"
            }

            guard let url = URL(string: urlString) else {
                XCTFail("seed=\(seed) iteration=\(iteration) mode=\(modeDescription) invalid generated URL \(urlString)")
                continue
            }

            XCTAssertNil(
                Router.route(for: url, scheme: schemeArgument),
                "seed=\(seed) iteration=\(iteration) mode=\(modeDescription) schemeArgument=\(schemeArgument.debugDescription) url=\(urlString)"
            )

            let startingTab = generator.nextInt(upperBound: 4)
            let startingPaywall = (generator.next() & 1) == 1
            let router = makeStartedRouter(tab: startingTab, showsPaywall: startingPaywall)
            let handled = router.handle(url, scheme: schemeArgument)

            XCTAssertFalse(
                handled,
                "seed=\(seed) iteration=\(iteration) mode=\(modeDescription) schemeArgument=\(schemeArgument.debugDescription) url=\(urlString)"
            )
            XCTAssertEqual(
                router.tab,
                startingTab,
                "seed=\(seed) iteration=\(iteration) mode=\(modeDescription) url=\(urlString)"
            )
            XCTAssertEqual(
                router.showsPaywall,
                startingPaywall,
                "seed=\(seed) iteration=\(iteration) mode=\(modeDescription) url=\(urlString)"
            )
        }
    }

    func testGeneratedHandleSequenceUpdatesOnlyModelledState() {
        let seed: UInt64 = 0x5EED_C009
        var generator = ShellKitSeededGenerator(seed: seed)

        let router = Router()
        var expectedTab = generator.nextInt(upperBound: 4)
        var expectedPaywall = (generator.next() & 1) == 1
        router.tab = expectedTab
        router.showsPaywall = expectedPaywall

        for step in 0..<128 {
            let kind = generator.nextInt(upperBound: 7)
            let urlString: String
            let expectedHandled: Bool
            var kindDescription = ""

            switch kind {
            case 0:
                urlString = shellKitGeneratedURLString(scheme: "sill", host: "library", generator: &generator)
                expectedHandled = true
                kindDescription = "widget library link"
                expectedTab = 0
            case 1:
                let alias = generator.pick(["paywall", "premium"])
                urlString = shellKitGeneratedURLString(scheme: "sill", host: alias, generator: &generator)
                expectedHandled = true
                kindDescription = "paywall alias \(alias)"
                expectedPaywall = true
            case 2:
                let host = generator.pick(["auth", "callback", "login", "oauth"])
                urlString = shellKitGeneratedURLString(scheme: "sill", host: host, generator: &generator)
                expectedHandled = false
                kindDescription = "auth host \(host)"
            case 3:
                let wrongScheme = generator.pick(["other", "https", "sill2", "widget"])
                let host = generator.pick(["library", "paywall", "premium"])
                urlString = shellKitGeneratedURLString(scheme: wrongScheme, host: host, generator: &generator)
                expectedHandled = false
                kindDescription = "wrong scheme \(wrongScheme) host \(host)"
            case 4:
                let host = generator.pick(["settings", "profile", "widgets", "paywall2", "library2", "premium2"])
                urlString = shellKitGeneratedURLString(scheme: "sill", host: host, generator: &generator)
                expectedHandled = false
                kindDescription = "unknown host \(host)"
            case 5:
                let canonicalHost = generator.pick(["library", "paywall", "premium"])
                let casedScheme = generator.mixedCase("sill")
                let casedHost = generator.mixedCase(canonicalHost)
                urlString = "\(casedScheme)://\(casedHost)"
                expectedHandled = true
                if canonicalHost == "library" {
                    kindDescription = "canonical widget link"
                    expectedTab = 0
                } else {
                    kindDescription = "canonical paywall alias \(canonicalHost)"
                    expectedPaywall = true
                }
            default:
                let host = generator.pick(["library", "paywall", "premium"])
                urlString = shellKitGeneratedURLString(scheme: "sill", host: host, generator: &generator)
                expectedHandled = true
                if host == "library" {
                    kindDescription = "decorated widget link"
                    expectedTab = 0
                } else {
                    kindDescription = "decorated paywall alias \(host)"
                    expectedPaywall = true
                }
            }

            guard let url = URL(string: urlString) else {
                XCTFail("seed=\(seed) step=\(step) kind=\(kind) (\(kindDescription)) invalid generated URL \(urlString)")
                continue
            }

            let handled = router.handle(url, scheme: "sill")
            XCTAssertEqual(
                handled,
                expectedHandled,
                "seed=\(seed) step=\(step) kind=\(kind) (\(kindDescription)) url=\(urlString)"
            )
            XCTAssertEqual(
                router.tab,
                expectedTab,
                "seed=\(seed) step=\(step) kind=\(kind) (\(kindDescription)) url=\(urlString)"
            )
            XCTAssertEqual(
                router.showsPaywall,
                expectedPaywall,
                "seed=\(seed) step=\(step) kind=\(kind) (\(kindDescription)) url=\(urlString)"
            )
        }
    }
}
