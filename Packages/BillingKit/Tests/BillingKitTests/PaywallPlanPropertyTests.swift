import Foundation
import XCTest
@testable import BillingKit

// VERIFY: not compiled in this environment (no Swift toolchain). Decimal,
// Locale, and BillingPackage initializer usage mirrors PaywallPlan.swift and
// PaywallPlanTests.swift.
//
// Seeded property tests for PaywallPlan. Each iteration derives its own seed
// deterministically from a base seed plus the iteration index, and every
// failure message reports that seed, so a failing case can be reproduced by
// re-running the generator with the reported seed. No new dependencies: the
// generator below is a hand-rolled SplitMix64.

private struct PaywallPropertyRNG {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func nextUInt64() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }

    mutating func nextInt(in range: ClosedRange<Int>) -> Int {
        let span = UInt64(range.upperBound - range.lowerBound + 1)
        return range.lowerBound + Int(nextUInt64() % span)
    }

    mutating func pick<T>(_ options: [T]) -> T {
        precondition(!options.isEmpty, "pick needs at least one option")
        let index = nextInt(in: 0...(options.count - 1))
        return options[index]
    }
}

/// One generated package plus the metadata the oracles need. `cents` is the
/// positive amount encoded in the formatted price, or nil when the generated
/// price is one PaywallPlan.decimal(from:) must refuse.
private struct PaywallPropertyCase {
    let package: BillingPackage
    let period: PaywallPlan.Period
    let cents: Int?
    let currencyMarker: String
    let trial: TrialEligibility
}

final class PaywallPlanPropertyTests: XCTestCase {

    // MARK: - decimal(from:) round-trips

    private func makePackage(
        _ identifier: String,
        price: String,
        trial: TrialEligibility = .unknown
    ) -> BillingPackage {
        BillingPackage(
            id: identifier,
            productId: "com.zeydev.sill" + identifier.replacingOccurrences(of: "$rc", with: ""),
            localizedPrice: price,
            trial: trial
        )
    }

    /// Parses a plain numeric test literal such as "99.99" exactly.
    private func amount(_ string: String) -> Decimal {
        guard let value = Decimal(string: string, locale: Locale(identifier: "en_US_POSIX")) else {
            XCTFail("bad numeric test literal \(string)")
            return 0
        }
        return value
    }

    /// The savings contract restated as an oracle: whole percent, nil unless
    /// the amount is a real saving, and never 100 after rounding.
    private func expectedSavingsPercent(baseline: Decimal, amount: Decimal) -> Int? {
        guard baseline > 0, amount > 0, amount < baseline else { return nil }
        let ratio = (1 - amount / baseline) * 100
        let percent = Int(NSDecimalNumber(decimal: ratio).doubleValue.rounded())
        guard percent > 0, percent < 100 else { return nil }
        return percent
    }

    // MARK: Exact-oracle savings

    func testDecimalRoundTripsCanonicallyFormattedAmounts() {
        // Fixed canonical forms first, including both grouping styles for the
        // same amount: "1,299.00" (comma grouping, dot decimal) and
        // "1.299,00" (dot grouping, comma decimal) both mean 1299.00.
        let examples: [(input: String, units: Int, cents: Int)] = [
            ("$1,299.00", 1299, 0),
            ("1.299,00 €", 1299, 0),
            ("1,299", 1299, 0),
            ("1.299", 1299, 0),
            ("US$1,299.00", 1299, 0),
            ("$4.99", 4, 99),
            ("4,99 €", 4, 99),
            ("$0.05", 0, 5),
            ("999", 999, 0),
            ("12,345,678.90", 12_345_678, 90),
            ("12.345.678,90", 12_345_678, 90),
        ]
        for example in examples {
            XCTAssertEqual(
                PaywallPlan.decimal(from: example.input),
                expectedDecimal(units: example.units, cents: example.cents),
                "input=\(example.input)"
            )
        }

        for iteration in 0..<300 {
            let seed = UInt64(0x5EED_0001) &+ (UInt64(iteration) &* 0x9E37_79B9_7F4A_7C15)
            var rng = PaywallPropertyRNG(seed: seed)

            // Positive totals only: the parser refuses zero, by design.
            let totalCents = rng.nextInt(in: 1...100_000_099)
            let units = totalCents / 100
            let centsPart = totalCents % 100
            let fraction = twoDigit(centsPart)
            let style = rng.nextInt(in: 0...8)

            let formatted: String
            switch style {
            case 0:
                formatted = "\(units).\(fraction)"
            case 1:
                formatted = "$\(grouped(units, separator: ",")).\(fraction)"
            case 2:
                formatted = "\(grouped(units, separator: ".")),\(fraction) €"
            case 3:
                formatted = "\(units),\(fraction)"
            case 4:
                formatted = "US$\(grouped(units, separator: ",")).\(fraction)"
            case 5:
                formatted = "\(grouped(units, separator: ".")),\(fraction)"
            case 6 where centsPart == 0:
                formatted = grouped(units, separator: ",")
            case 7 where centsPart == 0:
                formatted = grouped(units, separator: ".")
            case 8 where centsPart == 0:
                formatted = "\(units)"
            default:
                // Whole-amount styles with a non-zero fraction fall back to
                // the plain fractional form, which still round-trips.
                formatted = "\(units).\(fraction)"
            }

            XCTAssertEqual(
                PaywallPlan.decimal(from: formatted),
                expectedDecimal(units: units, cents: centsPart),
                "seed=\(seed) iteration=\(iteration) style=\(style) input=\(formatted) units=\(units) cents=\(centsPart)"
            )
        }
    }

    func testDecimalReturnsNilForDigitFreeStrings() {
        let fixed = ["", " ", "$", "€", "USD", ".", ",", "...", "---", "free", "Price unavailable", "$ . , €"]
        for input in fixed {
            XCTAssertNil(
                PaywallPlan.decimal(from: input),
                "input=\(input.debugDescription)"
            )
        }

        // No fragment contains an ASCII digit, so no concatenation can either.
        let fragments = ["", "$", "€", "£", "USD", "EUR", " ", ".", ",", "-", "--", "free", "n/a", "Price unavailable", "***"]
        for iteration in 0..<250 {
            let seed = UInt64(0x5EED_0002) &+ (UInt64(iteration) &* 0x9E37_79B9_7F4A_7C15)
            var rng = PaywallPropertyRNG(seed: seed)

            var input = ""
            let fragmentCount = rng.nextInt(in: 0...5)
            for _ in 0..<fragmentCount {
                input += rng.pick(fragments)
            }

            let context = "seed=\(seed) iteration=\(iteration) input=\(input.debugDescription)"
            XCTAssertFalse(
                input.contains { $0.isASCII && $0.isNumber },
                "generator produced a digit, which breaks the premise: \(context)"
            )
            XCTAssertNil(PaywallPlan.decimal(from: input), context)
        }
    }

    // MARK: - savingsPercent

    func testSavingsPercentIsNilOrInOneToNinetyNineAndNeverAcrossDifferingCurrencies() {
        let currencies = ["$", "€", "£"]
        for iteration in 0..<250 {
            let seed = UInt64(0x5EED_0003) &+ (UInt64(iteration) &* 0x9E37_79B9_7F4A_7C15)
            var rng = PaywallPropertyRNG(seed: seed)

            let monthlyCurrency = rng.pick(currencies)
            let annualCurrency = rng.pick(currencies)
            let lifetimeCurrency = rng.pick(currencies)

            // Price bands mirror real store pricing and keep every saving
            // away from the 99.5 rounding edge where a percent could round
            // to 100: the smallest annual amount per month (999/12 cents)
            // against the largest monthly amount (4999 cents) still leaves
            // a saving of about 98.3 percent.
            let monthlyCents = rng.nextInt(in: 99...4_999)
            let annualCents = rng.nextInt(in: 999...49_999)
            let lifetimeCents = rng.nextInt(in: 999...49_999)

            let rawMonthly = makePropertyCase(index: 0, period: .monthly, trial: .unknown, cents: monthlyCents, currencyMarker: monthlyCurrency, using: &rng)
            let rawAnnual = makePropertyCase(index: 1, period: .annual, trial: .unknown, cents: annualCents, currencyMarker: annualCurrency, using: &rng)
            let rawLifetime = makePropertyCase(index: 2, period: .lifetime, trial: .unknown, cents: lifetimeCents, currencyMarker: lifetimeCurrency, using: &rng)

            let inputCases = shuffled([rawLifetime, rawMonthly, rawAnnual], using: &rng)
            let plan = PaywallPlan(packages: inputCases.map { $0.package })

            let context = "seed=\(seed) iteration=\(iteration) monthly=\(rawMonthly.package.localizedPrice) annual=\(rawAnnual.package.localizedPrice) lifetime=\(rawLifetime.package.localizedPrice)"
            guard let monthlyRow = plan.rows.first(where: { $0.packageId == rawMonthly.package.id }),
                  let annualRow = plan.rows.first(where: { $0.packageId == rawAnnual.package.id }),
                  let lifetimeRow = plan.rows.first(where: { $0.packageId == rawLifetime.package.id }) else {
                XCTFail("plan dropped a generated row: \(context)")
                continue
            }

            assertSavingsPercentInRange(annualRow, context: context)
            assertSavingsPercentInRange(lifetimeRow, context: context)
            XCTAssertNil(monthlyRow.savingsPercent, "monthly never claims a saving: \(context)")
            XCTAssertNil(monthlyRow.savingsBasis, context)

            if annualCurrency != monthlyCurrency {
                XCTAssertNil(annualRow.savingsPercent, "annual saving claimed across differing currencies: \(context)")
                XCTAssertNil(annualRow.savingsBasis, "annual saving basis set across differing currencies: \(context)")
            }
            if lifetimeCurrency != annualCurrency {
                XCTAssertNil(lifetimeRow.savingsPercent, "lifetime saving claimed across differing currencies: \(context)")
                XCTAssertNil(lifetimeRow.savingsBasis, "lifetime saving basis set across differing currencies: \(context)")
            }
        }
    }

    // MARK: - Row ordering

    func testRowsAreStableSortByPeriodRankUnderPermutation() {
        for iteration in 0..<160 {
            let seed = UInt64(0x5EED_0004) &+ (UInt64(iteration) &* 0x9E37_79B9_7F4A_7C15)
            var rng = PaywallPropertyRNG(seed: seed)

            let count = rng.nextInt(in: 0...8)
            var cases: [PaywallPropertyCase] = []
            for index in 0..<count {
                let period = randomPeriod(using: &rng)
                cases.append(makePropertyCase(
                    index: index,
                    period: period,
                    trial: randomTrial(using: &rng),
                    cents: maybeValidCents(for: period, using: &rng),
                    currencyMarker: "$",
                    using: &rng
                ))
            }

            let baseContext = "seed=\(seed) iteration=\(iteration) input=\(describe(cases))"
            let basePlan = PaywallPlan(packages: cases.map { $0.package })
            XCTAssertEqual(
                basePlan.rows.map(\.packageId),
                stableGroupedByRank(cases).map { $0.package.id },
                "base order is not the stable rank sort: \(baseContext)"
            )

            for permutation in 0..<4 {
                let permutationSeed = seed &+ (UInt64(permutation + 1) &* 0xD1B5_4A32_D192_ED03)
                var permutationRNG = PaywallPropertyRNG(seed: permutationSeed)
                let permutedCases = shuffled(cases, using: &permutationRNG)
                let plan = PaywallPlan(packages: permutedCases.map { $0.package })

                let context = "seed=\(seed) permutationSeed=\(permutationSeed) iteration=\(iteration) permutation=\(permutation) input=\(describe(permutedCases))"

                // Stable relative to this permuted input.
                XCTAssertEqual(
                    plan.rows.map(\.packageId),
                    stableGroupedByRank(permutedCases).map { $0.package.id },
                    "permuted order is not the stable rank sort: \(context)"
                )

                // Rank sequence is non-decreasing and matches the ranks the
                // base input produced, so it is permutation-invariant.
                let ranks = plan.rows.map { periodRank($0.period) }
                XCTAssertEqual(ranks, ranks.sorted(), "ranks are not sorted: \(context)")
                XCTAssertEqual(
                    ranks,
                    basePlan.rows.map { periodRank($0.period) },
                    "rank sequence changed under permutation: \(context)"
                )

                // No row is lost or duplicated.
                XCTAssertEqual(
                    plan.rows.map(\.packageId).sorted(),
                    permutedCases.map { $0.package.id }.sorted(),
                    "row identities changed: \(context)"
                )

                // Within each rank the same set of rows appears as in the
                // base plan; only the within-rank order may differ.
                for rank in 0...3 {
                    let permutedIDs = plan.rows.filter { periodRank($0.period) == rank }.map(\.packageId).sorted()
                    let baseIDs = basePlan.rows.filter { periodRank($0.period) == rank }.map(\.packageId).sorted()
                    XCTAssertEqual(
                        permutedIDs,
                        baseIDs,
                        "rank \(rank) membership changed under permutation: \(context)"
                    )
                }
            }
        }
    }

    // MARK: - Recommended row

    func testRecommendedRowIsFirstEligibleAnnualWhenPresent() {
        for iteration in 0..<200 {
            let seed = UInt64(0x5EED_0005) &+ (UInt64(iteration) &* 0x9E37_79B9_7F4A_7C15)
            var rng = PaywallPropertyRNG(seed: seed)

            let count = rng.nextInt(in: 1...6)
            var periods: [PaywallPlan.Period] = []
            for _ in 0..<count {
                periods.append(randomPeriod(using: &rng))
            }
            if !periods.contains(.annual) {
                periods[rng.nextInt(in: 0...(count - 1))] = .annual
            }

            var trials: [TrialEligibility] = []
            for _ in 0..<count {
                trials.append(randomTrial(using: &rng))
            }
            let annualPositions = periods.enumerated().compactMap { entry in
                entry.element == .annual ? entry.offset : nil
            }
            trials[rng.pick(annualPositions)] = .eligible

            var cases: [PaywallPropertyCase] = []
            for index in 0..<count {
                cases.append(makePropertyCase(
                    index: index,
                    period: periods[index],
                    trial: trials[index],
                    cents: maybeValidCents(for: periods[index], using: &rng),
                    currencyMarker: "$",
                    using: &rng
                ))
            }

            // Oracle: the first eligible annual in input order. Stable
            // ordering keeps annuals in input order, so this is also the
            // first eligible annual among the rows. Price validity does not
            // matter for this branch.
            guard let expected = cases.first(where: { $0.period == .annual && $0.trial == .eligible }) else {
                XCTFail("seed=\(seed) iteration=\(iteration) generator forced no eligible annual: \(describe(cases))")
                continue
            }

            let plan = PaywallPlan(packages: cases.map { $0.package })
            assertOnlyRecommended(plan, packageId: expected.package.id, context: "seed=\(seed) iteration=\(iteration) input=\(describe(cases))")
        }
    }

    func testRecommendedRowIsCheapestPerMonthWhenNoEligibleAnnual() {
        for iteration in 0..<250 {
            let seed = UInt64(0x5EED_0006) &+ (UInt64(iteration) &* 0x9E37_79B9_7F4A_7C15)
            var rng = PaywallPropertyRNG(seed: seed)

            let count = rng.nextInt(in: 1...6)
            var periods: [PaywallPlan.Period] = []
            for _ in 0..<count {
                periods.append(randomPeriod(using: &rng))
            }
            let hasAnnualOrMonthly = periods.contains { $0 == .annual || $0 == .monthly }
            if !hasAnnualOrMonthly {
                let candidatePeriods: [PaywallPlan.Period] = [.annual, .monthly]
                periods[rng.nextInt(in: 0...(count - 1))] = rng.pick(candidatePeriods)
            }

            var trials: [TrialEligibility] = []
            for index in 0..<count {
                // No eligible annual anywhere. An eligible monthly must not
                // change the outcome, so non-annual trials stay random.
                if periods[index] == .annual {
                    trials.append(randomNonEligibleTrial(using: &rng))
                } else {
                    trials.append(randomTrial(using: &rng))
                }
            }

            var centsValues: [Int?] = []
            for index in 0..<count {
                centsValues.append(maybeValidCents(for: periods[index], using: &rng))
            }
            let hasValidCandidate = (0..<count).contains { index in
                (periods[index] == .annual || periods[index] == .monthly) && centsValues[index] != nil
            }
            if !hasValidCandidate {
                let candidatePositions = (0..<count).filter { index in
                    periods[index] == .annual || periods[index] == .monthly
                }
                let chosen = rng.pick(candidatePositions)
                centsValues[chosen] = validCents(for: periods[chosen], using: &rng)
            }

            var cases: [PaywallPropertyCase] = []
            for index in 0..<count {
                cases.append(makePropertyCase(
                    index: index,
                    period: periods[index],
                    trial: trials[index],
                    cents: centsValues[index],
                    currencyMarker: "$",
                    using: &rng
                ))
            }

            let context = "seed=\(seed) iteration=\(iteration) input=\(describe(cases))"
            XCTAssertFalse(
                cases.contains { $0.period == .annual && $0.trial == .eligible },
                "generator produced an eligible annual: \(context)"
            )

            guard let expected = cheapestPerMonth(cases) else {
                XCTFail("generator forced no valid annual or monthly candidate: \(context)")
                continue
            }

            let plan = PaywallPlan(packages: cases.map { $0.package })
            assertOnlyRecommended(plan, packageId: expected.package.id, context: context)
        }
    }

    func testRecommendedRowFallsBackToSingleRowOtherwise() {
        for iteration in 0..<200 {
            let seed = UInt64(0x5EED_0007) &+ (UInt64(iteration) &* 0x9E37_79B9_7F4A_7C15)
            var rng = PaywallPropertyRNG(seed: seed)
            let scenario = iteration % 4

            var periods: [PaywallPlan.Period] = []
            var trials: [TrialEligibility] = []
            var centsValues: [Int?] = []

            switch scenario {
            case 0:
                break
            case 1:
                // One row whose price does not parse: no comparison exists,
                // so the single row is recommended.
                let period = randomPeriod(using: &rng)
                periods.append(period)
                trials.append(period == .annual ? randomNonEligibleTrial(using: &rng) : randomTrial(using: &rng))
                centsValues.append(nil)
            case 2:
                // Several rows, no eligible annual, and no parseable annual
                // or monthly price: lifetime and other rows are excluded
                // from the per-month comparison, so nothing is recommended.
                let count = rng.nextInt(in: 2...7)
                for _ in 0..<count {
                    let period = randomPeriod(using: &rng)
                    periods.append(period)
                    trials.append(period == .annual ? randomNonEligibleTrial(using: &rng) : randomTrial(using: &rng))
                    if period == .annual || period == .monthly {
                        centsValues.append(nil)
                    } else {
                        centsValues.append(maybeValidCents(for: period, using: &rng))
                    }
                }
            default:
                // One lifetime or other row with a valid price: still no
                // per-month comparison, so the single row is recommended.
                let fallbackPeriods: [PaywallPlan.Period] = [.lifetime, .other]
                let period = rng.pick(fallbackPeriods)
                periods.append(period)
                trials.append(randomTrial(using: &rng))
                centsValues.append(validCents(for: period, using: &rng))
            }

            var cases: [PaywallPropertyCase] = []
            for index in periods.indices {
                cases.append(makePropertyCase(
                    index: index,
                    period: periods[index],
                    trial: trials[index],
                    cents: centsValues[index],
                    currencyMarker: "$",
                    using: &rng
                ))
            }

            let expectedID: String? = (scenario == 1 || scenario == 3) ? cases.first?.package.id : nil
            let plan = PaywallPlan(packages: cases.map { $0.package })
            let context = "seed=\(seed) iteration=\(iteration) scenario=\(scenario) input=\(describe(cases))"

            XCTAssertEqual(plan.recommendedRow?.packageId, expectedID, context)
            if expectedID != nil {
                XCTAssertEqual(plan.rows.filter { $0.isRecommended }.count, 1, context)
            } else {
                XCTAssertTrue(plan.rows.allSatisfy { !$0.isRecommended }, context)
            }
        }
    }

    // MARK: - Oracles

    private func periodRank(_ period: PaywallPlan.Period) -> Int {
        switch period {
        case .annual: return 0
        case .monthly: return 1
        case .lifetime: return 2
        case .other: return 3
        }
    }

    /// Stable sort by period rank, built by filtering the input once per
    /// rank so input order survives inside each rank.
    private func stableGroupedByRank(_ cases: [PaywallPropertyCase]) -> [PaywallPropertyCase] {
        var result: [PaywallPropertyCase] = []
        result.reserveCapacity(cases.count)
        for rank in 0...3 {
            for item in cases where periodRank(item.period) == rank {
                result.append(item)
            }
        }
        return result
    }

    /// Cheapest per month over parseable annual and monthly cases, in row
    /// order. Cross-multiplication on integer cents keeps this oracle
    /// independent of Decimal division. Ties keep the earliest row, matching
    /// the strict improvement check in PaywallPlan.
    private func cheapestPerMonth(_ cases: [PaywallPropertyCase]) -> PaywallPropertyCase? {
        var best: PaywallPropertyCase?
        for candidate in stableGroupedByRank(cases) {
            guard candidate.period == .annual || candidate.period == .monthly,
                  candidate.cents != nil else { continue }
            guard let current = best else {
                best = candidate
                continue
            }
            if isCheaperPerMonth(candidate, than: current) {
                best = candidate
            }
        }
        return best
    }

    private func isCheaperPerMonth(_ candidate: PaywallPropertyCase, than current: PaywallPropertyCase) -> Bool {
        guard let candidateCents = candidate.cents, let currentCents = current.cents else { return false }
        let candidateDenominator = candidate.period == .annual ? 12 : 1
        let currentDenominator = current.period == .annual ? 12 : 1
        return candidateCents * currentDenominator < currentCents * candidateDenominator
    }

    private func assertSavingsPercentInRange(_ row: PaywallPlan.Row, context: String) {
        if let percent = row.savingsPercent {
            XCTAssertTrue((1...99).contains(percent), "savingsPercent=\(percent) outside 1...99: \(context)")
            XCTAssertNotNil(row.savingsBasis, "savingsPercent without a basis: \(context)")
        } else {
            XCTAssertNil(row.savingsBasis, "savingsBasis without a savingsPercent: \(context)")
        }
    }

    private func assertOnlyRecommended(_ plan: PaywallPlan, packageId: String, context: String) {
        XCTAssertEqual(plan.recommendedRow?.packageId, packageId, context)
        XCTAssertEqual(
            plan.rows.filter { $0.isRecommended }.map(\.packageId),
            [packageId],
            "expected exactly one recommended row: \(context)"
        )
    }

    // MARK: - Generators and formatting

    private func randomPeriod(using rng: inout PaywallPropertyRNG) -> PaywallPlan.Period {
        let periods: [PaywallPlan.Period] = [.annual, .monthly, .lifetime, .other]
        return rng.pick(periods)
    }

    private func randomTrial(using rng: inout PaywallPropertyRNG) -> TrialEligibility {
        let trials: [TrialEligibility] = [.eligible, .ineligible, .unknown]
        return rng.pick(trials)
    }

    private func randomNonEligibleTrial(using rng: inout PaywallPropertyRNG) -> TrialEligibility {
        let trials: [TrialEligibility] = [.ineligible, .unknown]
        return rng.pick(trials)
    }

    private func token(for period: PaywallPlan.Period) -> String {
        switch period {
        case .annual: return "annual"
        case .monthly: return "monthly"
        case .lifetime: return "lifetime"
        case .other: return "credits"
        }
    }

    private func validCents(for period: PaywallPlan.Period, using rng: inout PaywallPropertyRNG) -> Int {
        switch period {
        case .annual: return rng.nextInt(in: 999...119_999)
        case .monthly: return rng.nextInt(in: 99...9_999)
        case .lifetime: return rng.nextInt(in: 999...149_999)
        case .other: return rng.nextInt(in: 99...9_999)
        }
    }

    private func maybeValidCents(for period: PaywallPlan.Period, using rng: inout PaywallPropertyRNG) -> Int? {
        if rng.nextInt(in: 0...3) == 0 { return nil }
        return validCents(for: period, using: &rng)
    }

    /// Builds a package whose identifiers contain exactly the intended
    /// period keyword. PaywallPlan reads the period from the identifiers and
    /// checks lifetime before annual before monthly, so each token below
    /// carries only its own keyword.
    private func makePropertyCase(
        index: Int,
        period: PaywallPlan.Period,
        trial: TrialEligibility,
        cents: Int?,
        currencyMarker: String,
        using rng: inout PaywallPropertyRNG
    ) -> PaywallPropertyCase {
        let token = token(for: period)
        let price: String
        if let cents {
            price = formattedPrice(cents: cents, currencyMarker: currencyMarker)
        } else {
            // Each string here parses to nil: digit-free, or an explicit
            // zero that the parser refuses to invent a price from.
            let invalidPrices = ["", "Price unavailable", "n/a", "$0.00"]
            price = rng.pick(invalidPrices)
        }
        let package = BillingPackage(
            id: "\(token)-\(index)",
            productId: "com.example.\(token)\(index)",
            localizedPrice: price,
            trial: trial
        )
        return PaywallPropertyCase(
            package: package,
            period: period,
            cents: cents,
            currencyMarker: currencyMarker,
            trial: trial
        )
    }

    private func shuffled<T>(_ values: [T], using rng: inout PaywallPropertyRNG) -> [T] {
        var result = values
        guard result.count > 1 else { return result }
        for index in stride(from: result.count - 1, through: 1, by: -1) {
            let swapIndex = rng.nextInt(in: 0...index)
            if swapIndex != index {
                result.swapAt(index, swapIndex)
            }
        }
        return result
    }

    private func describe(_ cases: [PaywallPropertyCase]) -> String {
        cases.map { item in
            let centsText = item.cents.map { String($0) } ?? "invalid"
            return "\(item.package.id)|\(item.period.rawValue)|\(item.package.localizedPrice)|\(item.trial)|\(centsText)"
        }
        .joined(separator: "; ")
    }

    private func formattedPrice(cents: Int, currencyMarker: String) -> String {
        let units = cents / 100
        let fraction = twoDigit(cents % 100)
        switch currencyMarker {
        case "€":
            return "\(grouped(units, separator: ".")),\(fraction) €"
        case "£":
            return "£\(grouped(units, separator: ",")).\(fraction)"
        default:
            return "$\(grouped(units, separator: ",")).\(fraction)"
        }
    }

    private func grouped(_ value: Int, separator: Character) -> String {
        let digits = Array(String(value))
        var reversed: [Character] = []
        var runLength = 0
        for digit in digits.reversed() {
            if runLength == 3 {
                reversed.append(separator)
                runLength = 0
            }
            reversed.append(digit)
            runLength += 1
        }
        return String(reversed.reversed())
    }

    private func twoDigit(_ value: Int) -> String {
        value < 10 ? "0\(value)" : "\(value)"
    }

    private func expectedDecimal(units: Int, cents: Int) -> Decimal {
        guard let value = Decimal(string: "\(units).\(twoDigit(cents))", locale: Locale(identifier: "en_US_POSIX")) else {
            XCTFail("generator produced an unparseable expected decimal")
            return Decimal(0)
        }
        return value
    }

    // MARK: - Exact-oracle savings, eligibility override, duplicates, malformed prices (fix wave)

    func testAnnualSavingsMatchExactOracle() {
        // Expected percents are hand-computed from the amounts; the oracle
        // below recomputes them from the formula, and rows must match both.
        // A cheaper same-currency annual row must claim savings; a row that
        // is not cheaper, is only equal, or rounds to 0 must claim nothing.
        let cases: [(monthly: String, annual: String, expected: Int?)] = [
            (monthly: "10.00", annual: "60.00", expected: 50),
            (monthly: "12.00", annual: "120.00", expected: 17),
            (monthly: "9.99", annual: "99.99", expected: 17),
            (monthly: "10.00", annual: "119.99", expected: nil),
            (monthly: "10.00", annual: "120.00", expected: nil),
            (monthly: "5.00", annual: "120.00", expected: nil),
            (monthly: "10.00", annual: "0.60", expected: nil),
        ]

        for testCase in cases {
            let plan = PaywallPlan(packages: [
                makePackage("$rc_monthly", price: "$\(testCase.monthly)"),
                makePackage("$rc_annual", price: "$\(testCase.annual)"),
            ])

            guard let annualRow = plan.rows.first(where: { $0.period == .annual }) else {
                XCTFail("missing annual row for monthly \(testCase.monthly) annual \(testCase.annual)")
                continue
            }

            let oracle = expectedSavingsPercent(
                baseline: amount(testCase.monthly),
                amount: amount(testCase.annual) / 12
            )
            let label = "monthly \(testCase.monthly) annual \(testCase.annual)"
            XCTAssertEqual(testCase.expected, oracle, "hand-computed value disagrees with oracle: \(label)")
            XCTAssertEqual(annualRow.savingsPercent, oracle, label)
            if oracle == nil {
                XCTAssertNil(annualRow.savingsBasis, label)
            } else {
                XCTAssertEqual(annualRow.savingsBasis, .comparedToMonthly, label)
            }
        }
    }

    func testLifetimeSavingsMatchExactOracle() {
        // Same contract against a single year of the annual plan: cheaper
        // must claim, not cheaper and equal must not.
        let cases: [(annual: String, lifetime: String, expected: Int?)] = [
            (annual: "100.00", lifetime: "80.00", expected: 20),
            (annual: "120.00", lifetime: "60.00", expected: 50),
            (annual: "99.99", lifetime: "49.99", expected: 50),
            (annual: "59.99", lifetime: "149.99", expected: nil),
            (annual: "100.00", lifetime: "100.00", expected: nil),
            (annual: "100.00", lifetime: "0.50", expected: nil),
        ]

        for testCase in cases {
            let plan = PaywallPlan(packages: [
                makePackage("$rc_annual", price: "$\(testCase.annual)"),
                makePackage("$rc_lifetime", price: "$\(testCase.lifetime)"),
            ])

            guard let lifetimeRow = plan.rows.first(where: { $0.period == .lifetime }) else {
                XCTFail("missing lifetime row for annual \(testCase.annual) lifetime \(testCase.lifetime)")
                continue
            }

            let oracle = expectedSavingsPercent(
                baseline: amount(testCase.annual),
                amount: amount(testCase.lifetime)
            )
            let label = "annual \(testCase.annual) lifetime \(testCase.lifetime)"
            XCTAssertEqual(testCase.expected, oracle, "hand-computed value disagrees with oracle: \(label)")
            XCTAssertEqual(lifetimeRow.savingsPercent, oracle, label)
            if oracle == nil {
                XCTAssertNil(lifetimeRow.savingsBasis, label)
            } else {
                XCTAssertEqual(lifetimeRow.savingsBasis, .comparedToAnnual, label)
            }
        }
    }

    func testSavingsRoundingTo100IsNeverClaimed() {
        // Lifetime 0.50 against annual 100.00 is exactly a 99.5 percent
        // saving, which rounds to 100. The plan must claim nothing.
        let lifetimePlan = PaywallPlan(packages: [
            makePackage("$rc_annual", price: "$100.00"),
            makePackage("$rc_lifetime", price: "$0.50"),
        ])
        let lifetime = lifetimePlan.rows.first { $0.period == .lifetime }
        XCTAssertNil(lifetime?.savingsPercent)
        XCTAssertNil(lifetime?.savingsBasis)

        // Annual 0.60 is 0.05 per month against monthly 10.00, again 99.5
        // percent before rounding, so it must also claim nothing.
        let annualPlan = PaywallPlan(packages: [
            makePackage("$rc_monthly", price: "$10.00"),
            makePackage("$rc_annual", price: "$0.60"),
        ])
        let annual = annualPlan.rows.first { $0.period == .annual }
        XCTAssertNil(annual?.savingsPercent)
        XCTAssertNil(annual?.savingsBasis)
    }

    func testCheaperAnnualInDifferentCurrencyClaimsNoSavings() {
        // The annual plan is cheaper per month, but the currencies cannot be
        // proven the same, so no saving may be claimed.
        let plan = PaywallPlan(packages: [
            makePackage("$rc_monthly", price: "10,00 \u{20AC}"),
            makePackage("$rc_annual", price: "$60.00"),
        ])

        let annual = plan.rows.first { $0.period == .annual }
        XCTAssertNil(annual?.savingsPercent)
        XCTAssertNil(annual?.savingsBasis)
    }

    // MARK: Eligibility override

    func testEligibilityDictionaryOverridesPackageTrialState() {
        // Both packages say ineligible, and monthly is cheaper per month.
        // Only the fresher dictionary entry makes the annual row a confirmed
        // trial, and that alone must recommend it.
        let plan = PaywallPlan(
            packages: [
                makePackage("$rc_monthly", price: "$4.99", trial: .ineligible),
                makePackage("$rc_annual", price: "$119.99", trial: .ineligible),
            ],
            eligibility: ["$rc_annual": .eligible]
        )

        let annual = plan.rows[0]
        XCTAssertEqual(annual.period, .annual)
        XCTAssertEqual(annual.trialText, PaywallPlan.freeTrialCopy)
        XCTAssertNil(annual.eligibilityNote)
        XCTAssertTrue(annual.isRecommended)
        XCTAssertEqual(annual.badge, PaywallPlan.recommendedBadgeCopy)
        XCTAssertEqual(plan.recommendedRow?.packageId, "$rc_annual")
        XCTAssertNil(plan.rows[1].trialText)
        XCTAssertFalse(plan.rows[1].isRecommended)

        // The dictionary also wins the other way: a package that says
        // eligible must not show trial copy when the dictionary says unknown.
        let downgraded = PaywallPlan(
            packages: [
                makePackage("$rc_annual", price: "$59.99", trial: .eligible),
            ],
            eligibility: ["$rc_annual": .unknown]
        )
        XCTAssertNil(downgraded.rows[0].trialText)
        XCTAssertEqual(downgraded.rows[0].eligibilityNote, PaywallPlan.neutralEligibilityCopy)
    }

    // MARK: Recommendation

    func testOnlyFirstDuplicateRowIsRecommended() {
        let plan = PaywallPlan(packages: [
            makePackage("$rc_annual", price: "$59.99", trial: .eligible),
            makePackage("$rc_monthly", price: "$9.99", trial: .ineligible),
            makePackage("$rc_annual", price: "$59.99", trial: .eligible),
        ])

        // Rows order annual, annual, monthly. Only the first annual row may
        // carry the recommendation and its badge.
        XCTAssertEqual(plan.rows.filter { $0.isRecommended }.count, 1)
        XCTAssertTrue(plan.rows[0].isRecommended)
        XCTAssertEqual(plan.rows[0].badge, PaywallPlan.recommendedBadgeCopy)
        XCTAssertFalse(plan.rows[1].isRecommended)
        XCTAssertNil(plan.rows[1].badge)
        XCTAssertFalse(plan.rows[2].isRecommended)
        XCTAssertEqual(plan.recommendedRow, plan.rows[0])
    }

    // MARK: Malformed prices

    func testDecimalRejectsLeadingMinusAndRanges() {
        // None of these is a single amount. Concatenating their digits would
        // invent a price, so each must parse to nil.
        let malformed = [
            "-$4.99",
            "\u{2212}$4.99",
            "$-4.99",
            "-4,99 \u{20AC}",
            "$4.99-$9.99",
            "$4.99 \u{2013} $9.99",
            "$4.99\u{2014}$9.99",
            "4.99 - 9.99",
        ]

        for price in malformed {
            XCTAssertNil(PaywallPlan.decimal(from: price), "must not invent an amount from \(price)")
        }
    }

    func testDecimalStillParsesSingleAmounts() {
        XCTAssertEqual(PaywallPlan.decimal(from: "$4.99"), amount("4.99"))
        XCTAssertEqual(PaywallPlan.decimal(from: "$1,299.00"), amount("1299.00"))
        XCTAssertEqual(PaywallPlan.decimal(from: "4,99 \u{20AC}"), amount("4.99"))
        XCTAssertNil(PaywallPlan.decimal(from: ""))
        XCTAssertNil(PaywallPlan.decimal(from: "Free"))
    }
}
