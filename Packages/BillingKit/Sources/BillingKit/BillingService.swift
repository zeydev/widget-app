import Foundation
import Observation
import RevenueCat

public enum BillingError: Error, Equatable, LocalizedError {
    case notConfigured
    case packageNotFound(String)
    case generic
    case cancelled
    /// Ask to Buy or SCA: the purchase is waiting for approval, so it is neither
    /// a failure nor a grant. Listen to `customerInfoStream` for the outcome.
    case pending
    case nothingToRestore
    case noOffering
    /// The RevenueCat identity does not match the signed-in account yet, so a
    /// purchase would attach to the anonymous id and never reach the backend.
    case identityNotReady

    public var errorDescription: String? {
        switch self {
        case .notConfigured: "Purchases are unavailable right now."
        case .packageNotFound: "That plan is no longer available."
        case .generic: "Purchase failed. Please try again."
        case .cancelled: "Purchase cancelled."
        case .pending: "Waiting for approval. You will be notified when it completes."
        case .nothingToRestore: "No previous purchase was found."
        case .noOffering: "Plans are unavailable right now."
        case .identityNotReady: "Still signing you in. Try again in a moment."
        }
    }
}

/// One paywall row, built from the current RevenueCat offering.
public struct BillingPackage: Identifiable, Equatable, Sendable {
    public let id: String            // RevenueCat package identifier, e.g. "$rc_annual"
    public let productId: String
    public let localizedPrice: String
    public let trial: TrialEligibility
    /// Free-trial length from the store's introductory offer. Nil when the
    /// product has no free trial, the offer is not a free trial, or the period
    /// could not be read.
    public let trialPeriod: TrialPeriod?

    public init(
        id: String,
        productId: String,
        localizedPrice: String,
        trial: TrialEligibility,
        trialPeriod: TrialPeriod? = nil
    ) {
        self.id = id
        self.productId = productId
        self.localizedPrice = localizedPrice
        self.trial = trial
        self.trialPeriod = trialPeriod
    }
}

/// The dates behind `isPremium`, for the paused state of placed widgets. Display
/// only: gate features on `BillingService.isPremium`, never on this.
public struct EntitlementStatus: Equatable, Sendable {
    public let isActive: Bool
    /// Nil for lifetime access, and for someone who never had `sill_pro`.
    public let expiresAt: Date?
    /// When RevenueCat's server answered. A cached answer keeps its old date.
    public let checkedAt: Date
    public let phase: PremiumPhase
    public let renewal: PlanRenewal

    public init(
        isActive: Bool, expiresAt: Date?, checkedAt: Date,
        phase: PremiumPhase = .none, renewal: PlanRenewal = .unknown
    ) {
        self.isActive = isActive
        self.expiresAt = expiresAt
        self.checkedAt = checkedAt
        self.phase = phase
        self.renewal = renewal
    }
}

/// RevenueCat wrapper. The `sill_pro` entitlement is the only source of
/// `isPremium`; never derive it from a stored preference.
@MainActor @Observable
public final class BillingService {
    public static let entitlementId = "sill_pro"

    public private(set) var isPremium = false
    /// Store product identifier of the active `sill_pro` entitlement, for
    /// showing which plan is current. Nil unless `isPremium` is true.
    public private(set) var activeProductId: String?
    /// Trial versus paid phase of the active `sill_pro` entitlement. Display
    /// and allowance-reset use only: `isPremium` stays the truth for access.
    public private(set) var premiumPhase: PremiumPhase = .none
    /// False until the first `CustomerInfo` arrives. A paywall gate should wait
    /// for this instead of treating the initial `false` as "not subscribed".
    public private(set) var hasLoadedEntitlement = false
    /// Nil until the first `CustomerInfo` arrives, which means unknown.
    public private(set) var entitlementStatus: EntitlementStatus?
    public private(set) var packages: [BillingPackage] = []
    /// Whether `entitlementStatus` comes from the store or may be a stored answer.
    public let verification = PlanVerification()
    /// False when the key was missing or refused; every call then throws `.notConfigured`.
    public let isConfigured: Bool

    @ObservationIgnored private var rcPackages: [String: Package] = [:]
    @ObservationIgnored private var warnedAboutEntitlement = false
    /// The RevenueCat user id the app expects. Set by `identify`, checked before
    /// every purchase.
    @ObservationIgnored private var expectedUserId: String?
    @ObservationIgnored private var tail: Task<Void, Never>?
    @ObservationIgnored private var streamTask: Task<Void, Never>?

    public init(apiKey: String) {
        let apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !apiKey.isEmpty,
              !BillingRules.isBlockedTestKey(apiKey, isDebugBuild: BillingRules.isDebugBuild) else {
            isConfigured = false
            return
        }
        Purchases.logLevel = BillingRules.isDebugBuild ? .debug : .warn
        // Anonymous until identify(userId:). RevenueCat app user id = Supabase user id.
        Purchases.configure(withAPIKey: apiKey)
        isConfigured = true
        streamTask = Task { [weak self] in
            for await info in Purchases.shared.customerInfoStream {
                self?.apply(info)
            }
        }
    }

    // MARK: Serialized calls
    // Identity, offerings, purchase and restore share one queue so a sign-out cannot race a purchase.

    private func enqueue<T: Sendable>(_ op: @escaping @MainActor () async throws -> T) async throws -> T {
        let previous = tail
        let task = Task { @MainActor () throws -> T in
            await previous?.value
            return try await op()
        }
        tail = Task { _ = try? await task.value }
        return try await task.value
    }

    /// Pass nil on sign-out. Returns false when the identity could not be applied,
    /// so a caller can refuse a purchase that would otherwise attach to the
    /// anonymous RevenueCat id. `isPremium` keeps its last verified value.
    @discardableResult
    public func identify(userId: String?) async -> Bool {
        guard isConfigured else { return false }
        do {
            try await enqueue { [self] in
                // Inside the queue: a purchase already waiting must not observe a
                // new expectation against the old RevenueCat identity.
                if expectedUserId != userId {
                    // What was confirmed was someone else's plan.
                    verification.invalidate()
                    expectedUserId = userId
                }
                if let userId {
                    if Purchases.shared.appUserID != userId {
                        let (info, _) = try await Purchases.shared.logIn(userId)
                        apply(info)
                    } else {
                        apply(try await Purchases.shared.customerInfo())
                    }
                } else if !Purchases.shared.isAnonymous {
                    apply(try await Purchases.shared.logOut())
                } else {
                    isPremium = false
                    activeProductId = nil
                    entitlementStatus = EntitlementStatus(isActive: false, expiresAt: nil, checkedAt: .now)
                    premiumPhase = .none
                }
            }
            return true
        } catch {
            return false
        }
    }

    /// Asks RevenueCat for the current status, for changes made outside the app
    /// such as a cancellation in Apple settings. A failure keeps the last
    /// verified answer and returns false. So does a call before `identify`.
    ///
    /// It takes no user id: it asks for the newest user passed to `identify`, so
    /// a late caller can't switch the identity back.
    @discardableResult
    public func refreshCustomerInfo() async -> Bool {
        guard isConfigured else { return false }
        let check = verification.beginCheck()
        do {
            try await enqueue { [self] in
                // The anonymous id has no plan, so its answer would say nothing.
                try await requireIdentity()
                apply(try await Purchases.shared.customerInfo(fetchPolicy: .fetchCurrent))
                verification.confirm(check)
            }
            return true
        } catch {
            verification.fail(check)
            return false
        }
    }

    /// Loads the current offering into `packages`, with trial eligibility per package.
    /// Throws `.noOffering` when the project has no current offering, which would
    /// otherwise render an empty paywall with nothing to explain it.
    public func loadOfferings() async throws {
        guard isConfigured else { throw BillingError.notConfigured }
        do {
          try await enqueue { [self] in
            guard let current = try await Purchases.shared.offerings().current,
                  !current.availablePackages.isEmpty else {
                rcPackages = [:]
                packages = []
                throw BillingError.noOffering
            }
            let available = current.availablePackages
            // VERIFY: async overload `checkTrialOrIntroDiscountEligibility(packages:)` returns [Package: IntroEligibility].
            let eligibility = await Purchases.shared.checkTrialOrIntroDiscountEligibility(packages: available)
            rcPackages = Dictionary(available.map { ($0.identifier, $0) }, uniquingKeysWith: { first, _ in first })
            packages = available.map { pkg in
                let intro = pkg.storeProduct.introductoryDiscount
                return BillingPackage(
                    id: pkg.identifier,
                    productId: pkg.storeProduct.productIdentifier,
                    localizedPrice: pkg.localizedPriceString,
                    trial: Self.map(eligibility[pkg]?.status,
                                    hasIntro: intro?.paymentMode == .freeTrial),
                    trialPeriod: Self.trialPeriod(from: intro)
                )
            }
          }
        } catch let error as BillingError {
          throw error
        } catch is CancellationError {
          throw BillingError.cancelled
        } catch {
          throw BillingError.generic
        }
    }

    public func purchase(packageId: String) async throws {
        guard isConfigured else { throw BillingError.notConfigured }
        do {
            try await enqueue { [self] in
                // Never buy or restore on the anonymous id. The store would charge,
                // the app would show premium from local CustomerInfo, and the
                // webhook would ignore a non-UUID id, so the backend never learns.
                try await requireIdentity()
                guard let pkg = rcPackages[packageId] else { throw BillingError.packageNotFound(packageId) }
                let visit = verification.visit
                let result = try await Purchases.shared.purchase(package: pkg)
                if result.userCancelled { throw BillingError.cancelled }
                apply(result.customerInfo)
                verification.confirm(visit)
            }
        } catch let error as BillingError {
            throw error
        } catch {
            throw Self.mapPurchaseError(error)
        }
    }

    /// Throws `.nothingToRestore` when restore succeeds but grants no `sill_pro`.
    public func restore() async throws {
        guard isConfigured else { throw BillingError.notConfigured }
        do {
          try await enqueue { [self] in
            // The same identity rule as purchase: a restore on the anonymous id
            // would grant premium locally and never reach the backend.
            try await requireIdentity()
            let visit = verification.visit
            apply(try await Purchases.shared.restorePurchases())
            verification.confirm(visit)
            if !isPremium { throw BillingError.nothingToRestore }
          }
        } catch let error as BillingError {
          throw error
        } catch is CancellationError {
          throw BillingError.cancelled
        } catch {
          throw BillingError.generic
        }
    }

    // MARK: Helpers

    /// Makes RevenueCat act as the signed-in account. A failed `identify` must not
    /// block a sale forever, so this retries the login once and only then gives up.
    private func requireIdentity() async throws {
        guard let expectedUserId else { throw BillingError.identityNotReady }
        if Purchases.shared.appUserID != expectedUserId {
            let (info, _) = try await Purchases.shared.logIn(expectedUserId)
            apply(info)
        }
        guard Purchases.shared.appUserID == expectedUserId else { throw BillingError.identityNotReady }
    }

    private func apply(_ info: CustomerInfo) {
        let entitlement = info.entitlements[Self.entitlementId]
        isPremium = entitlement?.isActive == true
        activeProductId = Self.resolvedActiveProductId(
            isPremium: isPremium,
            productIdentifier: entitlement?.productIdentifier
        )
        // VERIFY: purchases-ios v5 `EntitlementInfo.periodType` is `.trial`
        // for a free trial; intro, prepaid and normal are paid periods.
        if isPremium, let entitlement {
            premiumPhase = entitlement.periodType == .trial ? .trial : .paid
        } else {
            premiumPhase = .none
        }
        entitlementStatus = EntitlementStatus(
            isActive: isPremium, expiresAt: entitlement?.expirationDate, checkedAt: info.requestDate,
            phase: premiumPhase,
            renewal: entitlement.map {
                PlanRenewal.resolve(
                    willRenew: $0.willRenew, unsubscribeDetectedAt: $0.unsubscribeDetectedAt,
                    billingIssueDetectedAt: $0.billingIssueDetectedAt
                )
            } ?? .unknown
        )
        hasLoadedEntitlement = true
        #if DEBUG
        if !warnedAboutEntitlement, info.entitlements[Self.entitlementId] == nil, !info.entitlements.all.isEmpty {
            warnedAboutEntitlement = true
            // The usual cause of "premium never unlocks": the project's entitlement
            // has a different identifier, so every gate reads false forever.
            print("[BillingKit] No '\(Self.entitlementId)' entitlement. RevenueCat returned: "
                  + info.entitlements.all.keys.sorted().joined(separator: ", "))
        }
        #endif
    }

    /// Ask to Buy and SCA arrive as thrown errors, not as `userCancelled`.
    /// Mapping them keeps the UI from offering "try again" on a pending purchase.
    /// Unmapped SDK errors never reach the UI, so raw SDK text cannot leak.
    nonisolated static func mapPurchaseError(_ error: Error) -> Error {
        if error is CancellationError { return BillingError.cancelled }
        guard let code = error as? ErrorCode else { return BillingError.generic }
        switch code {
        case .purchaseCancelledError: return BillingError.cancelled
        case .paymentPendingError: return BillingError.pending
        default: return BillingError.generic
        }
    }

    /// Reads the free-trial length from the introductory offer. Only a free
    /// trial offer carries a duration; paid intro offers return nil so copy can
    /// never call them a free trial.
    // VERIFY: purchases-ios v5 `StoreProductDiscount.subscriptionPeriod` is a
    // `SubscriptionPeriod` with `value`, `unit` and `numberOfPeriods`.
    nonisolated static func trialPeriod(from discount: StoreProductDiscount?) -> TrialPeriod? {
        guard let discount, discount.paymentMode == .freeTrial else { return nil }
        let unit: TrialPeriod.Unit
        switch discount.subscriptionPeriod.unit {
        case .day: unit = .day
        case .week: unit = .week
        case .month: unit = .month
        case .year: unit = .year
        @unknown default: return nil
        }
        return TrialPeriod(
            value: discount.subscriptionPeriod.value,
            unit: unit,
            count: discount.numberOfPeriods
        )
    }

    /// The store product behind an entitlement, or nil when access is inactive.
    nonisolated static func resolvedActiveProductId(isPremium: Bool, productIdentifier: String?) -> String? {
        isPremium ? productIdentifier : nil
    }

    /// An unanswered or failed check stays `.unknown`, never `.eligible`.
    nonisolated static func map(_ status: IntroEligibilityStatus?, hasIntro: Bool) -> TrialEligibility {
        switch status {
        case .eligible?: return hasIntro ? .eligible : .ineligible
        case .ineligible?, .noIntroOfferExists?: return .ineligible
        case .unknown?, nil: return .unknown
        @unknown default: return .unknown
        }
    }
}
