import Foundation

/// A render-ready paywall built from the packages `BillingService` already loaded.
///
/// The plan is pure data. It does not import RevenueCat, does not call the store,
/// and does not own entitlement truth: `BillingService.isPremium` stays the only
/// answer to "is this user paid". It only turns `[BillingPackage]` plus trial
/// eligibility into ordered rows a view can draw.
///
/// Nothing here invents a value. A price is always the package's own localized
/// string, and `savingsPercent` is nil unless two of those strings parse to
/// comparable numbers in the same currency.
public struct PaywallPlan: Sendable {

    // MARK: Row

    public struct Row: Identifiable, Equatable, Sendable {
        /// The RevenueCat package identifier. Also the row's identity.
        public let id: String
        /// Pass this to `BillingService.purchase(packageId:)`.
        public let packageId: String
        /// The store product identifier behind the package. Matches
        /// `BillingService.activeProductId` when this row is the current plan.
        public let productId: String
        /// A default label: "Yearly", "Monthly", "Lifetime" or "Plan". Replace it
        /// when the offering carries better display names.
        public let title: String
        /// The package's own localized price string, copied unchanged.
        public let price: String
        /// "per year", "per month", "one time", or empty when the period is unknown.
        public let periodLabel: String
        /// "Recommended" on the recommended row, otherwise nil.
        public let badge: String?
        /// Free trial copy. Non-nil only for `.eligible`, so `.ineligible` and
        /// `.unknown` never read as a free trial.
        public let trialText: String?
        /// The store's free-trial length, only when `.eligible`. Nil when the
        /// offer has no readable free-trial period, so copy stays generic.
        public let trialPeriod: TrialPeriod?
        /// Neutral copy for `.unknown`, where the SDK could not answer. It makes no
        /// claim about a trial, a price or a charge.
        public let eligibilityNote: String?
        public let isRecommended: Bool
        /// Whole percent cheaper than `savingsBasis`. Nil when the plan cannot prove it.
        public let savingsPercent: Int?
        /// What `savingsPercent` is measured against, so a view can label it.
        public let savingsBasis: SavingsBasis?
        /// Annual price divided by twelve, formatted in the same locale style
        /// and currency marker as `price`. Nil for other periods or unparseable prices.
        public let monthlyEquivalent: String?
        public let period: Period

        /// Duration such as "7 days" for an eligible plan with a readable trial.
        public var trialDurationText: String? {
            trialPeriod?.durationText
        }

        /// Apple establishes the actual expiry at purchase. The device clock
        /// cannot predict that timestamp, especially for accelerated trials.
        public var trialRenewalTitle: String? {
            guard trialText != nil, let trialDurationText else { return nil }
            return "After \(trialDurationText)"
        }

        /// Short tile line such as "7 days free", or "Free trial" when the
        /// offer is eligible but its length is unknown.
        public var trialBadgeText: String? {
            guard trialText != nil else { return nil }
            if let trialPeriod { return "\(trialPeriod.durationText) free" }
            return "Free trial"
        }

        /// Primary action label for the selected plan.
        public var trialActionText: String? {
            guard trialText != nil else { return nil }
            if let trialPeriod { return "Try it free for \(trialPeriod.durationText)" }
            return "Start free trial"
        }
    }

    public enum Period: String, Equatable, Sendable {
        case annual, monthly, lifetime, other
    }

    public enum SavingsBasis: String, Equatable, Sendable {
        case comparedToMonthly, comparedToAnnual
    }

    // MARK: Copy

    /// The only free trial sentence this package can justify. Widths and durations
    /// are not known here, because RevenueCat reports eligibility without the offer.
    static let freeTrialCopy = "Includes a free trial"
    static let neutralEligibilityCopy = "Trial availability is confirmed at checkout."
    static let recommendedBadgeCopy = "Recommended"

    // MARK: State

    /// Annual, then monthly, then lifetime, then anything unrecognized. The order is
    /// stable within a rank, so the offering's own order survives.
    public let rows: [Row]

    public var isEmpty: Bool { rows.isEmpty }

    /// One yearly and one monthly plan, for a paywall with two tiles.
    public var subscriptionRows: [Row] {
        [Period.annual, .monthly].compactMap { period in rows.first { $0.period == period } }
    }

    public var recommendedRow: Row? {
        rows.first { $0.isRecommended }
    }

    /// The current subscription and the other plan it can switch to, matched
    /// by the store product identifier of the active entitlement. Nil when
    /// the active product is unknown, not one of these subscription rows, or
    /// there is no other plan to switch to.
    public func planSwitch(activeProductId: String?) -> PlanSwitch? {
        guard let activeProductId, !activeProductId.isEmpty else { return nil }
        let subscriptions = subscriptionRows
        guard let current = subscriptions.first(where: { $0.productId == activeProductId }),
              let next = subscriptions.first(where: { $0.id != current.id }) else { return nil }
        return PlanSwitch(current: current, next: next)
    }

    // MARK: Init

    /// - Parameters:
    ///   - packages: The packages `BillingService.loadOfferings()` produced.
    ///   - eligibility: Optional fresher eligibility keyed by package id, for
    ///     example after a restore. A missing key falls back to `package.trial`,
    ///     which the service already filled in.
    public init(packages: [BillingPackage], eligibility: [String: TrialEligibility] = [:]) {
        let ordered = Self.ordered(packages)

        var entries: [(package: BillingPackage, period: Period, state: TrialEligibility, amount: Decimal?)] = []
        entries.reserveCapacity(ordered.count)
        for package in ordered {
            entries.append((
                package: package,
                period: Self.period(for: package),
                state: eligibility[package.id] ?? package.trial,
                amount: Self.decimal(from: package.localizedPrice)
            ))
        }

        // The first monthly row is the savings baseline for the annual row.
        var monthly: (amount: Decimal, price: String)?
        for entry in entries where entry.period == .monthly {
            guard let amount = entry.amount else { continue }
            monthly = (amount, entry.package.localizedPrice)
            break
        }

        // A lifetime price has no recurring equivalent, so the only honest
        // comparison is against a single year of the annual plan.
        let annual = entries.first { $0.period == .annual && $0.amount != nil }

        let recommendedId = Self.recommendedId(in: entries)
        // Duplicate package ids must not mark every matching row: only the
        // first row carrying the recommended id is recommended.
        let recommendedIndex = recommendedId.flatMap { id in
            entries.firstIndex { $0.package.id == id }
        }

        self.rows = entries.indices.map { index in
            let entry = entries[index]
            let isRecommended = recommendedIndex.map { $0 == index } ?? false

            var savingsPercent: Int?
            var savingsBasis: SavingsBasis?
            if let amount = entry.amount {
                switch entry.period {
                case .annual:
                    if let monthly,
                       Self.sameCurrency(entry.package.localizedPrice, monthly.price),
                       let saving = Self.percentSaving(baseline: monthly.amount, amount: amount / 12) {
                        savingsPercent = saving
                        savingsBasis = .comparedToMonthly
                    }
                case .lifetime:
                    if let annual,
                       let annualAmount = annual.amount,
                       Self.sameCurrency(entry.package.localizedPrice, annual.package.localizedPrice),
                       let saving = Self.percentSaving(baseline: annualAmount, amount: amount) {
                        savingsPercent = saving
                        savingsBasis = .comparedToAnnual
                    }
                case .monthly, .other:
                    break
                }
            }

            let monthlyEquivalent: String?
            if entry.period == .annual, let amount = entry.amount {
                monthlyEquivalent = Self.monthlyEquivalent(from: entry.package.localizedPrice, amount: amount)
            } else {
                monthlyEquivalent = nil
            }

            return Row(
                id: entry.package.id,
                packageId: entry.package.id,
                productId: entry.package.productId,
                title: Self.title(for: entry.period),
                price: entry.package.localizedPrice,
                periodLabel: Self.periodLabel(for: entry.period),
                badge: isRecommended ? Self.recommendedBadgeCopy : nil,
                trialText: entry.state == .eligible ? Self.freeTrialCopy : nil,
                trialPeriod: entry.state == .eligible ? entry.package.trialPeriod : nil,
                eligibilityNote: entry.state == .unknown ? Self.neutralEligibilityCopy : nil,
                isRecommended: isRecommended,
                savingsPercent: savingsPercent,
                savingsBasis: savingsBasis,
                monthlyEquivalent: monthlyEquivalent,
                period: entry.period
            )
        }
    }
}

/// The active subscription and the other plan available to switch to.
public struct PlanSwitch: Equatable, Sendable {
    public let current: PaywallPlan.Row
    public let next: PaywallPlan.Row

    public init(current: PaywallPlan.Row, next: PaywallPlan.Row) {
        self.current = current
        self.next = next
    }

    /// Primary action label: "Switch to Yearly" or "Switch to Monthly".
    public var actionTitle: String { "Switch to \(next.title)" }

    /// Supporting line under the sheet title.
    public var activeDetail: String { "\(current.title) is active on this Apple ID." }
}

// MARK: - Pure helpers

extension PaywallPlan {

    private static func ordered(_ packages: [BillingPackage]) -> [BillingPackage] {
        packages.enumerated()
            .sorted { lhs, rhs in
                let left = rank(lhs.element)
                let right = rank(rhs.element)
                if left != right { return left < right }
                return lhs.offset < rhs.offset
            }
            .map(\.element)
    }

    private static func rank(_ package: BillingPackage) -> Int {
        switch period(for: package) {
        case .annual: return 0
        case .monthly: return 1
        case .lifetime: return 2
        case .other: return 3
        }
    }

    /// The service exposes package and product identifiers, not a period, so the
    /// period comes from the identifiers RevenueCat and the store already use.
    private static func period(for package: BillingPackage) -> Period {
        let haystack = (package.id + " " + package.productId).lowercased()
        if haystack.contains("life") || haystack.contains("forever") { return .lifetime }
        if haystack.contains("annual") || haystack.contains("year") { return .annual }
        if haystack.contains("month") { return .monthly }
        return .other
    }

    /// A confirmed trial on the annual plan is the strongest reason to recommend it.
    /// Otherwise the cheapest per month wins. Lifetime is excluded from that
    /// comparison because it has no month to compare.
    private static func recommendedId(
        in entries: [(package: BillingPackage, period: Period, state: TrialEligibility, amount: Decimal?)]
    ) -> String? {
        if let trial = entries.first(where: { $0.period == .annual && $0.state == .eligible }) {
            return trial.package.id
        }

        var cheapest: (id: String, perMonth: Decimal)?
        for entry in entries {
            guard let amount = entry.amount else { continue }
            let perMonth: Decimal
            switch entry.period {
            case .annual: perMonth = amount / 12
            case .monthly: perMonth = amount
            case .lifetime, .other: continue
            }
            if let current = cheapest, current.perMonth <= perMonth { continue }
            cheapest = (entry.package.id, perMonth)
        }
        if let cheapest { return cheapest.id }

        // A single row needs no comparison to be the only sensible choice.
        return entries.count == 1 ? entries[0].package.id : nil
    }

    private static func title(for period: Period) -> String {
        switch period {
        case .annual: return "Yearly"
        case .monthly: return "Monthly"
        case .lifetime: return "Lifetime"
        case .other: return "Plan"
        }
    }

    private static func periodLabel(for period: Period) -> String {
        switch period {
        case .annual: return "per year"
        case .monthly: return "per month"
        case .lifetime: return "one time"
        case .other: return ""
        }
    }

    /// `(baseline - amount) / baseline`, whole percent, nil unless it is a real
    /// saving. Used only when both numbers came from localized price strings.
    /// A rounded percent of 100 is never claimed: an unrounded saving of 99.5
    /// or more would round to 100, so it returns nil instead.
    private static func percentSaving(baseline: Decimal, amount: Decimal) -> Int? {
        guard baseline > 0, amount > 0, amount < baseline else { return nil }
        let ratio = (1 - amount / baseline) * 100
        let percent = Int(NSDecimalNumber(decimal: ratio).doubleValue.rounded())
        guard percent > 0, percent < 100 else { return nil }
        return percent
    }

    private static func sameCurrency(_ lhs: String, _ rhs: String) -> Bool {
        guard !lhs.isEmpty, !rhs.isEmpty else { return false }
        return currencySignature(lhs) == currencySignature(rhs)
    }

    /// Everything that is not a digit, a separator or whitespace, which is the
    /// currency marker in every locale RevenueCat formats for.
    private static func currencySignature(_ localizedPrice: String) -> String {
        localizedPrice.filter { character in
            !(character.isASCII && character.isNumber)
                && character != "."
                && character != ","
                && !character.isWhitespace
        }
        .lowercased()
    }

    /// Formats one twelfth of an annual price in the same currency marker and
    /// locale punctuation as the localized price. Returns nil instead of
    /// guessing when the input has no parseable amount.
    static func monthlyEquivalent(from localizedPrice: String, amount: Decimal) -> String? {
        guard amount > 0, let layout = priceLayout(localizedPrice) else { return nil }
        let monthly = amount / 12
        guard monthly > 0 else { return nil }

        var value = monthly
        var rounded = Decimal()
        NSDecimalRound(&rounded, &value, layout.fractionDigits, .plain)
        guard rounded > 0 else { return nil }
        let text = NSDecimalNumber(decimal: rounded)
            .description(withLocale: Locale(identifier: "en_US_POSIX"))
        let parts = text.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        var whole = String(parts[0])
        var fraction = parts.count > 1 ? String(parts[1]) : ""
        if fraction.count < layout.fractionDigits {
            fraction += String(repeating: "0", count: layout.fractionDigits - fraction.count)
        } else if fraction.count > layout.fractionDigits {
            fraction = String(fraction.prefix(layout.fractionDigits))
        }

        // Insert grouping marks from the right so the currency placement and
        // locale punctuation of the store's price string stay intact.
        let grouping = layout.groupingSeparator ?? (layout.decimalSeparator == "," ? "." : ",")
        var grouped = ""
        for (offset, character) in whole.reversed().enumerated() {
            if offset > 0, offset % 3 == 0 { grouped.append(contentsOf: grouping) }
            grouped.append(character)
        }
        whole = String(grouped.reversed())
        let number = layout.fractionDigits > 0
            ? "\(whole)\(layout.decimalSeparator ?? ".")\(fraction)"
            : whole
        return layout.prefix + number + layout.suffix
    }

    private struct PriceLayout {
        let prefix: String
        let suffix: String
        let decimalSeparator: String?
        let groupingSeparator: String?
        let fractionDigits: Int
    }

    private static func priceLayout(_ localizedPrice: String) -> PriceLayout? {
        guard let firstDigit = localizedPrice.firstIndex(where: { $0.isASCII && $0.isNumber }),
              let lastDigit = localizedPrice.lastIndex(where: { $0.isASCII && $0.isNumber }) else {
            return nil
        }
        let prefix = String(localizedPrice[..<firstDigit])
        let suffix = String(localizedPrice[localizedPrice.index(after: lastDigit)...])
        let numeric = Array(localizedPrice[firstDigit...lastDigit])
        func isDigit(_ character: Character) -> Bool { character.isASCII && character.isNumber }

        // Every non-digit inside the amount is a candidate separator. That keeps
        // grouping marks such as an apostrophe (CHF 12'000.00) or a space
        // (12 000,00 €) instead of substituting a comma or dot.
        let nonDigits = numeric.enumerated().filter { !isDigit($0.element) }
        var decimalSeparator: Character?
        var fractionDigits = 0
        var groupingSeparator: Character?
        if let lastSeparator = nonDigits.last {
            let tail = numeric[(lastSeparator.offset + 1)...]
            if (tail.count == 1 || tail.count == 2), tail.allSatisfy(isDigit) {
                decimalSeparator = lastSeparator.element
                fractionDigits = tail.count
                groupingSeparator = numeric[..<lastSeparator.offset].last(where: { !isDigit($0) })
            } else {
                groupingSeparator = lastSeparator.element
            }
        }

        return PriceLayout(
            prefix: prefix,
            suffix: suffix,
            decimalSeparator: decimalSeparator.map(String.init),
            groupingSeparator: groupingSeparator.map(String.init),
            fractionDigits: fractionDigits
        )
    }

    /// Parses a localized price such as "$4.99", "4,99 €" or "US$1,299.00".
    /// Returns nil rather than guessing, so no price and no saving is invented.
    static func decimal(from localizedPrice: String) -> Decimal? {
        // Reject a leading minus and price ranges instead of stripping the
        // dash and concatenating the digits into an invented amount. A dash
        // before any digit is a leading minus ("-$4.99", "$-4.99"); a dash
        // with a digit on both sides separates two amounts ("$4.99-$9.99",
        // or the en-dash spelling). Neither is a single price.
        let dashCharacters: Set<Character> = ["-", "\u{2013}", "\u{2014}", "\u{2212}"]
        let characters = Array(localizedPrice)
        for (offset, character) in characters.enumerated() where dashCharacters.contains(character) {
            let hasDigitBefore = characters.prefix(offset).contains { $0.isASCII && $0.isNumber }
            let hasDigitAfter = characters.dropFirst(offset + 1).contains { $0.isASCII && $0.isNumber }
            guard hasDigitBefore, !hasDigitAfter else { return nil }
        }

        let separators: Set<Character> = [".", ","]

        var digits = ""
        for character in localizedPrice
        where (character.isASCII && character.isNumber) || separators.contains(character) {
            digits.append(character)
        }
        guard digits.contains(where: { $0.isASCII && $0.isNumber }) else { return nil }

        // One or two digits after the last separator means it is the decimal mark.
        // Three or more means grouping, so the value is a whole number.
        // Limitation: three-decimal currencies (for example KWD or BHD, where
        // "1.234" carries thousandths) are not supported. Without a currency
        // code, "1.234" cannot be told apart from grouping in a two-decimal
        // currency, so such prices parse as whole numbers. Do not guess one.
        let lastSeparator = digits.lastIndex(where: { separators.contains($0) })
        var hasDecimalMark = false
        if let lastSeparator {
            let tail = digits[digits.index(after: lastSeparator)...]
            hasDecimalMark = tail.count == 1 || tail.count == 2
        }

        // Keep the digits. The decimal mark becomes ".", every other separator is a
        // grouping mark and is dropped.
        var normalized = ""
        for index in digits.indices {
            let character = digits[index]
            if separators.contains(character) {
                if let lastSeparator, index == lastSeparator, hasDecimalMark {
                    normalized.append(".")
                }
            } else {
                normalized.append(character)
            }
        }

        guard !normalized.isEmpty,
              let value = Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX")),
              value > 0 else { return nil }
        return value
    }
}
