import Foundation
import XCTest
@testable import AppConfigKit

/// Seeded generated validation tests for `AppConfig` (no new dependencies).
///
/// A tiny SplitMix64 generator builds keys, tokens, URL shapes and padding
/// deterministically. Every failure message carries the seed, the case
/// index, the key and the exact value (`debugDescription`, so padding and
/// tabs stay visible), so a failure can be replayed from the message alone.
///
/// The expectations restate the rules in `AppConfig.swift` as written:
/// - `required` (SUPABASE_URL, SUPABASE_ANON_KEY, APP_URL_SCHEME, AppGroupID)
///   reads the trimmed dictionary, throws `.missing` when empty, then
///   `.placeholder` when the value contains "$(" or "your-".
/// - `optional` (service keys) reads the trimmed dictionary and turns a
///   placeholder value into "" (off). Only RevenueCat then refuses a
///   `test_` prefix in release, after that placeholder conversion.
/// - `optionalURL` (PRIVACY_POLICY_URL, TERMS_OF_SERVICE_URL, APP_STORE_URL)
///   reads the trimmed `cleaned` dictionary like every other field: trim
///   first, then empty/placeholder after trimming means off, the trimmed
///   string is validated, and errors carry the trimmed value.
final class AppConfigGeneratedTests: XCTestCase {
    private let valid: [String: String] = [
        "SUPABASE_URL": "https://project.supabase.co",
        "SUPABASE_ANON_KEY": "anon-key",
        "APP_URL_SCHEME": "sill",
        "AppGroupID": "group.com.you.sill",
        "REVENUECAT_API_KEY": "",
        "POSTHOG_API_KEY": "",
        "POSTHOG_HOST": "",
        "PRIVACY_POLICY_URL": "https://example.com/privacy",
        "TERMS_OF_SERVICE_URL": "https://example.com/terms",
        "APP_STORE_URL": "",
    ]

    private let optionalURLKeys = [
        "PRIVACY_POLICY_URL",
        "TERMS_OF_SERVICE_URL",
        "APP_STORE_URL",
    ]

    private let requiredKeys = [
        "SUPABASE_URL",
        "SUPABASE_ANON_KEY",
        "APP_URL_SCHEME",
        "AppGroupID",
    ]

    private let whitespacePads = ["", " ", "  ", "\t", "\n", "\r\n", " \t\n "]
    private let whitespaceOnlyPads = [" ", "   ", "\t", "\n", "\r\n", " \t\n "]

    /// SplitMix64: fixed output for a fixed seed on every platform, using
    /// only overflow operators on `UInt64`.
    private struct SeededGenerator {
        private var state: UInt64

        init(seed: UInt64) {
            state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed
        }

        mutating func nextUInt64() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var value = state
            value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
            value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
            return value ^ (value >> 31)
        }

        mutating func below(_ bound: Int) -> Int {
            precondition(bound > 0, "bound must be positive")
            return Int(nextUInt64() % UInt64(bound))
        }

        mutating func pick<T>(_ values: [T]) -> T {
            values[below(values.count)]
        }

        /// Lowercase letters and digits only: never contains "-", "_", "$("
        /// or a "your-" / "test_" fragment unless the caller adds one.
        mutating func token() -> String {
            let alphabet: [Character] = Array("abcdefghijklmnopqrstuvwxyz0123456789")
            var result = ""
            for _ in 0..<(4 + below(9)) {
                result.append(alphabet[below(alphabet.count)])
            }
            return result
        }

        mutating func padded(_ core: String, pads: [String]) -> String {
            pick(pads) + core + pick(pads)
        }
    }

    private func makeContext(seed: UInt64, index: Int, key: String, value: String) -> String {
        "seed=\(seed) case=\(index) key=\(key) value=\(value.debugDescription)"
    }

    private func makeConfig(
        overrides: [String: String] = [:],
        requireProductionKeys: Bool = false,
        context: String
    ) -> AppConfig? {
        do {
            return try AppConfig(
                values: valid.merging(overrides) { _, new in new },
                requireProductionKeys: requireProductionKeys
            )
        } catch {
            XCTFail("\(context): unexpected throw \(error)")
            return nil
        }
    }

    private func assertConfigThrows(
        _ expected: AppConfigError,
        overrides: [String: String],
        requireProductionKeys: Bool = false,
        context: String
    ) {
        do {
            _ = try AppConfig(
                values: valid.merging(overrides) { _, new in new },
                requireProductionKeys: requireProductionKeys
            )
            XCTFail("\(context): expected \(expected) but config was accepted")
        } catch let error as AppConfigError {
            XCTAssertEqual(error, expected, "\(context): exact error")
        } catch {
            XCTFail("\(context): unexpected non-AppConfigError \(error)")
        }
    }

    private func optionalURL(for key: String, in config: AppConfig) -> URL? {
        switch key {
        case "PRIVACY_POLICY_URL":
            return config.privacyPolicyURL
        case "TERMS_OF_SERVICE_URL":
            return config.termsOfServiceURL
        case "APP_STORE_URL":
            return config.appStoreURL
        default:
            XCTFail("unknown optional URL key \(key.debugDescription)")
            return nil
        }
    }

    private func serviceKeyValue(for key: String, in config: AppConfig) -> String {
        switch key {
        case "REVENUECAT_API_KEY":
            return config.revenueCatAPIKey
        case "POSTHOG_API_KEY":
            return config.postHogAPIKey
        case "POSTHOG_HOST":
            return config.postHogHost
        case "SUPABASE_ANON_KEY":
            return config.supabaseAnonKey
        default:
            XCTFail("unknown service key \(key.debugDescription)")
            return ""
        }
    }

    // MARK: - Generated optional URLs (unpadded)

    /// Category by iteration (0 off-empty, 1 off-placeholder, 2 valid https,
    /// 3 invalid scheme, 4 https without a dotted host, 5 malformed) so every
    /// category is exercised for every key; tokens and host shapes are seeded.
    func testGeneratedOptionalURLsOffValidAndInvalid() {
        let seed: UInt64 = 0x5EED_0001
        var rng = SeededGenerator(seed: seed)
        var seenOff = 0
        var seenValid = 0
        var seenInvalid = 0

        for iteration in 0..<90 {
            let key = optionalURLKeys[iteration % optionalURLKeys.count]
            var value = ""
            var expectedError: AppConfigError?
            var expectedValidString: String?

            switch iteration % 6 {
            case 0:
                value = ""
                seenOff += 1
            case 1:
                // Placeholder substring anywhere means off, even when the
                // rest of the value is a perfectly valid https URL.
                switch rng.below(4) {
                case 0:
                    value = "$(\(key))"
                case 1:
                    value = "your-\(rng.token())"
                case 2:
                    value = "https://example.com/your-\(rng.token())"
                default:
                    value = "\(rng.token())-your-\(rng.token())"
                }
                seenOff += 1
            case 2:
                switch rng.below(4) {
                case 0:
                    value = "https://\(rng.token()).example.com/\(rng.token())"
                case 1:
                    value = "https://example.com/\(rng.token())"
                case 2:
                    value = "https://\(rng.token()).\(rng.token()).example.com"
                default:
                    value = "https://example.com"
                }
                expectedValidString = value
                seenValid += 1
            case 3:
                if rng.below(2) == 0 {
                    value = "http://\(rng.token()).example.com/\(rng.token())"
                } else {
                    value = "ftp://example.com/\(rng.token())"
                }
                expectedError = .invalidURL(key, value)
                seenInvalid += 1
            case 4:
                switch rng.below(3) {
                case 0:
                    value = "https://localhost/\(rng.token())"
                case 1:
                    value = "https://\(rng.token())/\(rng.token())"
                default:
                    value = "https://\(rng.token())"
                }
                expectedError = .invalidURL(key, value)
                seenInvalid += 1
            default:
                switch rng.below(6) {
                case 0:
                    value = "not-a-url-\(rng.token())"
                case 1:
                    value = "://example.com/\(rng.token())"
                case 2:
                    value = "https://"
                case 3:
                    value = "//example.com/\(rng.token())"
                case 4:
                    value = rng.token()
                default:
                    // Scheme is http, so this throws whatever host the
                    // parser does or does not extract from it.
                    value = "http:example.com/\(rng.token())"
                }
                expectedError = .invalidURL(key, value)
                seenInvalid += 1
            }

            let message = makeContext(seed: seed, index: iteration, key: key, value: value)
            if let error = expectedError {
                assertConfigThrows(error, overrides: [key: value], context: message)
            } else {
                guard let config = makeConfig(overrides: [key: value], context: message) else {
                    continue
                }
                let actual = optionalURL(for: key, in: config)
                if let expectedString = expectedValidString {
                    XCTAssertEqual(actual?.absoluteString, expectedString, message)
                } else {
                    XCTAssertNil(actual, "\(message): placeholder/empty means off")
                }
            }
        }

        XCTAssertGreaterThan(seenOff, 0, "seed=\(seed): off cases generated")
        XCTAssertGreaterThan(seenValid, 0, "seed=\(seed): valid cases generated")
        XCTAssertGreaterThan(seenInvalid, 0, "seed=\(seed): invalid cases generated")
    }

    // MARK: - Generated optional URLs (whitespace padded, trimmed value)

    /// Trimmed oracle: the padded value is trimmed first; empty or
    /// placeholder after trimming means off, a valid trimmed https URL is
    /// accepted as the trimmed core, and anything else throws
    /// `.invalidURL(key, trimmedCore)` carrying the trimmed value.
    private func assertTrimmedOptionalURL(key: String, rawValue: String, context: String) {
        let core = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if core.isEmpty || core.contains("$(") || core.contains("your-") {
            guard let config = makeConfig(overrides: [key: rawValue], context: context) else {
                return
            }
            XCTAssertNil(
                optionalURL(for: key, in: config),
                "\(context): placeholder/empty trimmed value means off"
            )
            return
        }

        if let url = URL(string: core), url.scheme == "https",
           url.host?.contains(".") == true {
            guard let config = makeConfig(overrides: [key: rawValue], context: context) else {
                return
            }
            XCTAssertEqual(
                optionalURL(for: key, in: config)?.absoluteString,
                url.absoluteString,
                "\(context): trimmed value accepted"
            )
        } else {
            assertConfigThrows(
                .invalidURL(key, core),
                overrides: [key: rawValue],
                context: context
            )
        }
    }

    func testGeneratedOptionalURLWhitespacePaddingUsesTrimmedValue() {
        let seed: UInt64 = 0x5EED_0002
        var rng = SeededGenerator(seed: seed)

        for iteration in 0..<72 {
            let key = optionalURLKeys[iteration % optionalURLKeys.count]
            let core: String
            switch iteration % 6 {
            case 0:
                core = "https://\(rng.token()).example.com/\(rng.token())"
            case 1:
                core = "http://\(rng.token()).example.com/\(rng.token())"
            case 2:
                core = "https://localhost/\(rng.token())"
            case 3:
                core = ""
            case 4:
                switch rng.below(3) {
                case 0:
                    core = "$(\(key))"
                case 1:
                    core = "your-\(rng.token())"
                default:
                    core = "https://example.com/your-\(rng.token())"
                }
            default:
                core = "not-a-url-\(rng.token())"
            }

            var leadingPad = rng.pick(whitespacePads)
            let trailingPad = rng.pick(whitespacePads)
            if leadingPad.isEmpty && trailingPad.isEmpty {
                leadingPad = " "
            }
            let value = leadingPad + core + trailingPad
            let message = makeContext(seed: seed, index: iteration, key: key, value: value)
            assertTrimmedOptionalURL(key: key, rawValue: value, context: message)
        }
    }

    // MARK: - Generated service keys

    /// RevenueCat is the only key with a release `test_` refusal, and the
    /// placeholder-to-off conversion runs before that check (AppConfig.swift
    /// lines 44-47), so a placeholder-shaped test key is off, never refused.
    func testGeneratedRevenueCatKeysReleaseAndPlaceholderRules() {
        let seed: UInt64 = 0x5EED_0003
        let key = "REVENUECAT_API_KEY"
        var rng = SeededGenerator(seed: seed)

        for iteration in 0..<126 {
            var value = ""
            var expectedStored = ""
            var throwsInRelease = false

            switch iteration % 7 {
            case 0:
                value = rng.pick(["appl_", "pk_", "rc_", ""]) + rng.token()
                expectedStored = value
            case 1:
                value = "test_" + rng.token()
                expectedStored = value
                throwsInRelease = true
            case 2:
                // Near misses: the refusal is a case-sensitive "test_" prefix.
                switch rng.below(5) {
                case 0:
                    value = "Test_" + rng.token()
                case 1:
                    value = "TEST_" + rng.token()
                case 2:
                    value = "test" + rng.token()
                case 3:
                    value = "atest_" + rng.token()
                default:
                    value = "_test_" + rng.token()
                }
                expectedStored = value
            case 3:
                switch rng.below(4) {
                case 0:
                    value = "$(\(rng.token()))"
                case 1:
                    value = "your-\(rng.token())"
                case 2:
                    value = "\(rng.token())your-\(rng.token())"
                default:
                    value = "$(REVENUECAT_API_KEY)"
                }
                expectedStored = ""
            case 4:
                // Placeholder-shaped test keys: converted to "" first, so
                // release mode must not throw `.testKeyInRelease`.
                switch rng.below(4) {
                case 0:
                    value = "test_your-\(rng.token())"
                case 1:
                    value = "your-test_\(rng.token())"
                case 2:
                    value = "test_$(REVENUECAT_API_KEY)"
                default:
                    value = "$(test_\(rng.token()))"
                }
                expectedStored = ""
            case 5:
                value = ""
                expectedStored = ""
            default:
                value = "sdk_" + rng.token() + "_" + rng.token()
                expectedStored = value
            }

            let message = makeContext(seed: seed, index: iteration, key: key, value: value)
            guard let debugConfig = makeConfig(
                overrides: [key: value],
                requireProductionKeys: false,
                context: "\(message) mode=debug"
            ) else {
                continue
            }
            XCTAssertEqual(
                debugConfig.revenueCatAPIKey,
                expectedStored,
                "\(message) mode=debug: stored key"
            )

            if throwsInRelease {
                assertConfigThrows(
                    .testKeyInRelease,
                    overrides: [key: value],
                    requireProductionKeys: true,
                    context: "\(message) mode=release"
                )
            } else {
                guard let releaseConfig = makeConfig(
                    overrides: [key: value],
                    requireProductionKeys: true,
                    context: "\(message) mode=release"
                ) else {
                    continue
                }
                XCTAssertEqual(
                    releaseConfig.revenueCatAPIKey,
                    expectedStored,
                    "\(message) mode=release: stored key"
                )
            }
        }
    }

    /// PostHog keys are optional service keys with no release test-key rule:
    /// plain and even `test_`-prefixed values are stored verbatim in both
    /// modes, placeholders and whitespace-only values become "".
    func testGeneratedOptionalServiceKeysPlaceholderMeansOff() {
        let seed: UInt64 = 0x5EED_0004
        let keys = ["POSTHOG_API_KEY", "POSTHOG_HOST"]
        var rng = SeededGenerator(seed: seed)

        for iteration in 0..<80 {
            let key = keys[iteration % keys.count]
            var value = ""
            var expectedStored = ""

            switch iteration % 5 {
            case 0:
                if key == "POSTHOG_HOST" {
                    value = rng.below(2) == 0
                        ? "us.posthog.com"
                        : "\(rng.token()).\(rng.token()).com"
                } else {
                    value = "phc_" + rng.token()
                }
                expectedStored = value
            case 1:
                value = "test_" + rng.token()
                expectedStored = value
            case 2:
                switch rng.below(3) {
                case 0:
                    value = "$(\(key))"
                case 1:
                    value = "your-\(rng.token())"
                default:
                    value = "\(rng.token())-$( \(rng.token()))"
                }
                expectedStored = ""
            case 3:
                value = ""
                expectedStored = ""
            default:
                value = rng.pick(whitespaceOnlyPads)
                expectedStored = ""
            }

            let message = makeContext(seed: seed, index: iteration, key: key, value: value)
            for requireProductionKeys in [false, true] {
                guard let config = makeConfig(
                    overrides: [key: value],
                    requireProductionKeys: requireProductionKeys,
                    context: "\(message) requireProductionKeys=\(requireProductionKeys)"
                ) else {
                    continue
                }
                XCTAssertEqual(
                    serviceKeyValue(for: key, in: config),
                    expectedStored,
                    "\(message) requireProductionKeys=\(requireProductionKeys): stored key"
                )
            }
        }
    }

    /// SUPABASE_ANON_KEY is a required service key: placeholders throw
    /// `.placeholder`, empty throws `.missing`, near-miss spellings and even
    /// a `test_` prefix are stored (the release refusal is RevenueCat-only).
    func testGeneratedRequiredServiceKeyPlaceholderRejection() {
        let seed: UInt64 = 0x5EED_0005
        let key = "SUPABASE_ANON_KEY"
        var rng = SeededGenerator(seed: seed)

        for iteration in 0..<75 {
            var value = ""
            var expectedError: AppConfigError?
            var expectedStored: String?

            switch iteration % 5 {
            case 0:
                switch rng.below(3) {
                case 0:
                    value = rng.token()
                case 1:
                    value = "anon_" + rng.token()
                default:
                    value = "eyJ" + rng.token()
                }
                expectedStored = value
            case 1:
                value = rng.below(2) == 0
                    ? "$(\(key))"
                    : "$(\(rng.token()))"
                expectedError = .placeholder(key)
            case 2:
                switch rng.below(3) {
                case 0:
                    value = "your-\(rng.token())"
                case 1:
                    value = "your-anon-key"
                default:
                    value = "\(rng.token())-your-\(rng.token())"
                }
                expectedError = .placeholder(key)
            case 3:
                // Near misses: detection is a case-sensitive substring check
                // for "$(" and "your-", so all of these are real values.
                switch rng.below(5) {
                case 0:
                    value = "YOUR-\(rng.token())"
                case 1:
                    value = "Your-\(rng.token())"
                case 2:
                    value = "$ (\(rng.token()))"
                case 3:
                    value = "$x(\(rng.token()))"
                default:
                    value = "test_" + rng.token()
                }
                expectedStored = value
            default:
                value = ""
                expectedError = .missing(key)
            }

            let message = makeContext(seed: seed, index: iteration, key: key, value: value)
            for requireProductionKeys in [false, true] {
                let modeMessage =
                    "\(message) requireProductionKeys=\(requireProductionKeys)"
                if let error = expectedError {
                    assertConfigThrows(
                        error,
                        overrides: [key: value],
                        requireProductionKeys: requireProductionKeys,
                        context: modeMessage
                    )
                } else if let stored = expectedStored {
                    guard let config = makeConfig(
                        overrides: [key: value],
                        requireProductionKeys: requireProductionKeys,
                        context: modeMessage
                    ) else {
                        continue
                    }
                    XCTAssertEqual(
                        config.supabaseAnonKey,
                        stored,
                        "\(modeMessage): stored key"
                    )
                }
            }
        }
    }

    // MARK: - Generated whitespace trimming invariants

    /// Every field read from `cleaned` is trimmed at both ends (internal
    /// whitespace is preserved) and stored as its core value. Covers the
    /// required SUPABASE_URL, the service keys, the scheme and AppGroupID.
    /// The unpadded optional privacy URL in the base fixture is the control.
    func testGeneratedWhitespaceTrimmingInvariants() {
        let seed: UInt64 = 0x5EED_0006
        var rng = SeededGenerator(seed: seed)

        for iteration in 0..<72 {
            let supabaseCore = "https://\(rng.token()).supabase.co"
            let anonCore = rng.below(2) == 0
                ? rng.token()
                : "\(rng.token()) \(rng.token()) \(rng.token())"
            let schemeCore = rng.token()
            let groupCore = rng.below(2) == 0
                ? "group.com.\(rng.token())"
                : "group.\(rng.token()).\(rng.token())"
            let revenueCatCore = "appl_" + rng.token()
            let postHogKeyCore = "phc_" + rng.token()
            let postHogHostCore = "\(rng.token()).example.com"

            let overrides: [String: String] = [
                "SUPABASE_URL": rng.padded(supabaseCore, pads: whitespacePads),
                "SUPABASE_ANON_KEY": rng.padded(anonCore, pads: whitespacePads),
                "APP_URL_SCHEME": rng.padded(schemeCore, pads: whitespacePads),
                "AppGroupID": rng.padded(groupCore, pads: whitespacePads),
                "REVENUECAT_API_KEY": rng.padded(revenueCatCore, pads: whitespacePads),
                "POSTHOG_API_KEY": rng.padded(postHogKeyCore, pads: whitespacePads),
                "POSTHOG_HOST": rng.padded(postHogHostCore, pads: whitespacePads),
            ]
            let message =
                "seed=\(seed) case=\(iteration) trimmed cores:"
                + " supabase=\(supabaseCore.debugDescription)"
                + " anon=\(anonCore.debugDescription)"
                + " scheme=\(schemeCore.debugDescription)"
                + " group=\(groupCore.debugDescription)"
                + " revenueCat=\(revenueCatCore.debugDescription)"
                + " postHogKey=\(postHogKeyCore.debugDescription)"
                + " postHogHost=\(postHogHostCore.debugDescription)"
                + " overrides=\(overrides)"

            guard let config = makeConfig(overrides: overrides, context: message) else {
                continue
            }
            XCTAssertEqual(config.supabaseURL.absoluteString, supabaseCore, message)
            XCTAssertEqual(config.supabaseAnonKey, anonCore, message)
            XCTAssertEqual(config.urlScheme, schemeCore, message)
            XCTAssertEqual(config.appGroupID, groupCore, message)
            XCTAssertEqual(config.revenueCatAPIKey, revenueCatCore, message)
            XCTAssertEqual(config.postHogAPIKey, postHogKeyCore, message)
            XCTAssertEqual(config.postHogHost, postHogHostCore, message)
            XCTAssertEqual(
                config.privacyPolicyURL?.absoluteString,
                "https://example.com/privacy",
                "\(message): unpadded base optional URL unchanged"
            )
        }

        // Errors raised from the trimmed dictionary carry the trimmed value:
        // a padded http / dotless SUPABASE_URL throws with the core, and a
        // padded bad AppGroupID throws `.invalidAppGroup(core)`.
        for iteration in 0..<24 {
            let core = iteration % 2 == 0
                ? "http://\(rng.token()).supabase.co"
                : "https://\(rng.token())"
            let value = rng.pick(whitespacePads) + core + rng.pick(whitespacePads)
            assertConfigThrows(
                .invalidURL("SUPABASE_URL", core),
                overrides: ["SUPABASE_URL": value],
                context: makeContext(
                    seed: seed, index: 1000 + iteration, key: "SUPABASE_URL", value: value
                )
            )
        }

        for iteration in 0..<24 {
            let core: String
            switch iteration % 3 {
            case 0:
                core = "com.\(rng.token()).app"
            case 1:
                core = "group.\(rng.token())"
            default:
                core = "group."
            }
            let value = rng.pick(whitespacePads) + core + rng.pick(whitespacePads)
            assertConfigThrows(
                .invalidAppGroup(core),
                overrides: ["AppGroupID": value],
                context: makeContext(
                    seed: seed, index: 2000 + iteration, key: "AppGroupID", value: value
                )
            )
        }
    }

    /// Whitespace-only required values trim to empty and throw `.missing`;
    /// padded placeholders still throw `.placeholder` (trimming happens in
    /// `required` before either check, and before URL/AppGroup validation).
    func testGeneratedWhitespaceOnlyAndPaddedPlaceholderRequiredValues() {
        let seed: UInt64 = 0x5EED_0007
        var rng = SeededGenerator(seed: seed)

        for iteration in 0..<48 {
            let key = requiredKeys[iteration % requiredKeys.count]
            let value: String
            let expected: AppConfigError

            if iteration % 2 == 0 {
                value = rng.pick(whitespaceOnlyPads)
                expected = .missing(key)
            } else {
                let core = rng.below(2) == 0
                    ? "$(\(key))"
                    : "your-\(rng.token())"
                value = rng.pick(whitespacePads) + core + rng.pick(whitespacePads)
                expected = .placeholder(key)
            }

            assertConfigThrows(
                expected,
                overrides: [key: value],
                context: makeContext(seed: seed, index: iteration, key: key, value: value)
            )
        }
    }
}
