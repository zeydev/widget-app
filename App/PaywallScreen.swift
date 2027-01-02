import BillingKit
import DesignKit
import SharedStore
import SwiftUI
import TelemetryKit
import WidgetCore

/// The Developer menu's pretend store. Nothing is bought and nothing unlocks;
/// it only shows what the paywall looks like in each case.
struct PaywallSimulation: Equatable {
    /// Screens that otherwise need a tap on a purchase button first.
    enum Screen { case timeline, placement }

    var trialUsed = false
    var opens: Screen? = nil
    /// Developer-only: show "Your plan." with this store product active.
    var activeProductId: String? = nil

    var packages: [BillingPackage] {
        let trial: TrialEligibility = trialUsed ? .ineligible : .eligible
        let week = trialUsed ? nil : TrialPeriod(value: 1, unit: .week)
        return [
            BillingPackage(id: "$rc_annual", productId: "simulated.annual", localizedPrice: "$29.99", trial: trial, trialPeriod: week),
            BillingPackage(id: "$rc_monthly", productId: "simulated.monthly", localizedPrice: "$4.99", trial: trial, trialPeriod: week),
        ]
    }
}

/// A real paywall on top of `BillingService`, in the approved two-tile layout.
///
/// It renders `PaywallPlan`, which owns the ordering, trial copy rules,
/// savings, and monthly equivalent, so this view never decides that a plan is
/// cheaper or that a trial exists. Premium still comes only from
/// `BillingService.isPremium`.
struct PaywallScreen: View {
    /// The widget the paywall talks about.
    struct Hero {
        let design: WidgetDesign
        let size: WidgetSize
        var weather: WeatherData? = nil
        var health: HealthData? = nil
        var web: [String: JSONValue]? = nil
        var phone = PhoneValues()
        var state: WidgetInteractionState? = nil
    }

    /// Why the paywall is up. It picks the words, not the plans.
    enum Moment: Equatable {
        /// The first widget is built.
        case ready
        /// The free changes are used up and another one was asked for.
        case keepChanging
        /// Sill was reopened with a first widget and no plan.
        case waiting
        /// A plan ended.
        case ended
        case general
    }

    let billing: BillingService
    let privacyURL: URL?
    let termsURL: URL?
    /// Nil hides the button, when there is nothing to go back to.
    var onClose: (() -> Void)?
    var hero: Hero? = nil
    var moment: Moment = .general
    /// Active subscribers opening this from Settings switch plans instead of
    /// choosing one. Falls back to the premium state when the active product
    /// is unknown or plans cannot be loaded.
    var managesPlan: Bool = false
    var allowance: BuildAllowanceController? = nil
    /// Called after a purchase or restore activates premium. When nil,
    /// success closes like the settings sheet always did.
    var onPurchased: (() -> Void)? = nil
    /// A way on for test builds with no store. Never set in App Store builds.
    var onContinueFree: (() -> Void)? = nil
    var closeSymbol: String = "xmark"
    /// Required for live checkout so the store sees the device's Supabase user.
    var preparePurchase: (() async -> Bool)? = nil
    var simulation: PaywallSimulation? = nil

    @Environment(\.theme) private var theme
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.verticalSizeClass) private var verticalSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.colorScheme) private var colorScheme

    @State private var plan: PaywallPlan?
    @State private var selectedId: String?
    @State private var loading = false
    @State private var attempted = false
    @State private var working = false
    @State private var restoring = false
    @State private var message: String?
    @State private var previousRestoreMessage: String?
    @State private var restoreResultCount = 0
    @State private var identicalResults = 0
    @State private var resultVisible = false
    @AccessibilityFocusState(for: .voiceOver) private var restoreMessageFocused: Bool
    private static let restoreMessageID = "paywall-restore-result"
    @State private var showingTimeline = false
    @State private var customerID: String?
    @State private var showingCustomerCenter = false
    @State private var finished = false

    private var rows: [PaywallPlan.Row] { plan?.subscriptionRows ?? [] }
    private var selectedRow: PaywallPlan.Row? { rows.first { $0.id == selectedId } }
    /// Active subscribers from Settings see "Your plan."; simulation covers
    /// both directions without a real purchase.
    private var isManagingPlan: Bool {
        if let simulation { return simulation.activeProductId != nil }
        return managesPlan && billing.isPremium
    }
    private var activeProductId: String? {
        if let simulation { return simulation.activeProductId }
        return billing.activeProductId
    }
    private var planSwitch: PlanSwitch? {
        guard isManagingPlan, let plan else { return nil }
        return plan.planSwitch(activeProductId: activeProductId)
    }
    private var isLoadingManagedPlan: Bool {
        isManagingPlan && plan == nil && (loading || !attempted)
    }
    /// While a purchase finishes the flow moves on by itself, without this
    /// screen flashing in between.
    private var showsPremium: Bool { simulation == nil && billing.isPremium && !working }
    private var showsPlans: Bool { !showsPremium && !showingTimeline }
    private var scrollsWithPlans: Bool { textSize >= .xxLarge || verticalSize == .compact }
    private var restoreAbovePlans: Bool { scrollsWithPlans && showsPlans && !rows.isEmpty }

    private var analyticsScreen: SillScreen? {
        guard simulation == nil else { return nil }
        guard billing.isConfigured else { return .previewPaywall }
        guard attempted, !loading else { return nil }
        return rows.isEmpty ? .storeUnavailable : .paywall
    }

    var body: some View {
        Group {
            if let activeSwitch = planSwitch {
                planSwitchLayout(activeSwitch)
            } else if scrollsWithPlans {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 0) {
                            header
                            mainContent
                            footer
                        }
                        .frame(maxWidth: 520)
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 8)
                    }
                    .clipped() // Keep scrolling prices and feedback below the status bar.
                    .onChange(of: restoreResultCount) {
                        guard identicalResults < 2 || !resultVisible else { return }
                        // Move only as far as needed to reveal the entire result.
                        withAnimation(Motion.out(Motion.Duration.standard, reduceMotion: reduceMotion || voiceOver)) {
                            proxy.scrollTo(Self.restoreMessageID)
                        }
                    }
                }
            } else {
                VStack(spacing: 0) {
                    GeometryReader { proxy in
                        ScrollView {
                            VStack(spacing: 0) {
                                header
                                mainContent
                            }
                            .frame(maxWidth: 520)
                            .frame(maxWidth: .infinity)
                            .padding(.bottom, 26)
                            // On a tall iPhone the spacers share the spare
                            // height, instead of one gap above the prices.
                            .frame(minHeight: proxy.size.height, alignment: .top)
                        }
                        .scrollBounceBehavior(.basedOnSize)
                    }
                    // The prices stay in view on every iPhone.
                    footer
                        .frame(maxWidth: 520)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .background(paywallBackground.ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("paywall")
        .onChange(of: restoreResultCount) {
            if identicalResults > 1, let message {
                // Leave focus on Restore. Refocusing the same text can be silent.
                if voiceOver {
                    AccessibilityNotification.Announcement("Same result again. \(message)").post()
                }
            } else {
                restoreMessageFocused = true
            }
        }
        .interactiveDismissDisabled(working || onClose == nil)
        .sillScreen(analyticsScreen)
        .sheet(isPresented: $showingCustomerCenter, onDismiss: {
            guard simulation == nil, let id = customerID, billing.checkoutCustomerID == id else { return }
            Task { _ = await billing.refreshCustomerInfo() }
        }) {
            if let customerID {
                SillCustomerCenter(billing: billing, customerID: customerID)
            }
        }
        .task {
            allowance?.refresh(billing: billing)
            await load()
        }
        // Approved later, for example by a parent (Ask to Buy).
        .onChange(of: billing.isPremium) { _, isPremium in
            if isPremium, !working, simulation == nil { finish() }
        }
    }

    @ViewBuilder private var mainContent: some View {
        if isManagingPlan {
            if isLoadingManagedPlan {
                ProgressView("Loading plans")
                    .tint(theme.accent)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 120)
            } else if plan == nil {
                usageCard.padding(.horizontal, 20)
                unavailableState
                    .padding(.horizontal, 24)
                    .padding(.vertical, 70)
            } else {
                VStack(spacing: 0) {
                    premiumState
                    messageText
                        .padding(.horizontal, 24)
                }
            }
        } else if showsPremium {
            premiumState
        } else if showingTimeline, let row = selectedRow {
            timelineContent(row)
        } else {
            plansContent
        }
    }

    @ViewBuilder private var paywallBackground: some View {
        theme.background
        if isManagingPlan {
            SillPearlGlow()
        } else if !showingTimeline {
            let tint = hero.map { $0.design.glow($0.size, in: colorScheme) } ?? theme.accent
            SillPearlGlow(placement: .offer(tint))
        }
    }

    // MARK: Header

    private var header: some View {
        HStack {
            if showingTimeline || onClose != nil {
                SillRoundButton(
                    symbol: showingTimeline ? "chevron.left" : closeSymbol,
                    label: showingTimeline ? "Back to plans"
                        : (closeSymbol == "chevron.left" ? "Back" : "Close")
                ) {
                    if showingTimeline {
                        withAnimation(Motion.out(Motion.Duration.standard, reduceMotion: reduceMotion)) {
                            showingTimeline = false
                            message = nil
                        }
                    } else {
                        if simulation == nil { Telemetry.capture(SillEvent.paywallClosed) }
                        onClose?()
                    }
                }
                .disabled(working)
                .accessibilityIdentifier("paywall-close")
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: 44)
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .padding(.bottom, 4)
    }

    // MARK: Plans

    @ViewBuilder private var plansContent: some View {
        // The first body pass runs before `.task`. Treat "not attempted yet" as
        // loading so the unavailable state cannot flash for one frame.
        if plan == nil && (loading || !attempted) {
            ProgressView("Loading plans")
                .tint(theme.accent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 120)
        } else if !rows.isEmpty {
            VStack(spacing: 0) {
                if moment == .waiting || moment == .ended {
                    returnSection
                } else {
                    offerSection
                }
            }
            .padding(.horizontal, 24)
        } else {
            unavailableState
                .padding(.horizontal, 24)
                .padding(.vertical, 70)
        }
    }

    @ViewBuilder private var messageText: some View {
        if let message {
            messageLabel(message)
                .accessibilityIdentifier("paywall-message")
        }
    }

    private func messageLabel(_ text: String, attempts: Int = 0) -> some View {
        // The mark switches in place at completion, including with Reduce Motion.
        let symbol = attempts.isMultiple(of: 2) ? "exclamationmark.circle.fill" : "exclamationmark.circle"
        let label = attempts > 0 ? Text("\(Image(systemName: symbol)) \(text)") : Text(text)
        return label
            .accessibilityLabel(Text(text))
            .accessibilityValue(attempts > 1 ? "Same result \(attempts) times" : "")
            .font(theme.body(size: 13))
            .foregroundStyle(theme.danger)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(.top, 10)
    }

    /// Takes the height the text leaves free, up to `maxWidth`, and never
    /// gets shorter than `minHeight`; a short screen scrolls instead.
    private func heroTile(_ hero: Hero, isLarge: Bool) -> some View {
        let maxWidth: CGFloat = switch hero.size {
        case .small: 240
        case .medium: 360
        case .large: 270
        case .extraLarge: 190
        }
        let minHeight: CGFloat = hero.size == .medium ? (isLarge ? 161 : 142) : (isLarge ? 190 : 156)
        return SillWidgetTile(
            design: hero.design, size: hero.size, weather: hero.weather,
            health: hero.health, web: hero.web, phone: hero.phone, state: hero.state
        )
        .overlay {
            // In dark mode a black widget disappears into the background.
            // Match the approved hairline ring plus a faint edge light.
            if colorScheme == .dark {
                GeometryReader { proxy in
                    let width = proxy.size.width
                    let height = proxy.size.height
                    let radius = 22 * width / CGFloat(hero.size.referenceWidth)
                    ZStack {
                        RoundedRectangle(cornerRadius: radius + 2.5, style: .continuous)
                            .stroke(Color.white.opacity(0.035), lineWidth: 5)
                            .frame(width: width + 5, height: height + 5)
                        RoundedRectangle(cornerRadius: radius + 0.5, style: .continuous)
                            .stroke(Color.white.opacity(0.22), lineWidth: 1)
                            .frame(width: width + 1, height: height + 1)
                    }
                    .position(x: width / 2, y: height / 2)
                }
                .allowsHitTesting(false)
            }
        }
        .shadow(color: .black.opacity(0.13), radius: 10, x: 0, y: 6)
        .frame(maxWidth: maxWidth)
        .frame(minHeight: minHeight, idealHeight: minHeight)
    }

    private func headline(_ text: String, size: CGFloat = 38) -> some View {
        Text(text)
            .sillHeadline(size: size)
            .multilineTextAlignment(.center)
            .accessibilityAddTraits(.isHeader)
    }

    /// The first visit: the full widget, what a plan gives, then the plans.
    /// Gaps follow the approved 428pt Doop page; the final spacer absorbs
    /// extra height on larger phones.
    private var offerSection: some View {
        // Leave room for a one-line checkout error before scrolling is needed.
        let compact = (message != nil || previousRestoreMessage != nil) && !scrollsWithPlans
        return VStack(spacing: 0) {
            if let hero {
                // Medium spans the page. The others fit beside the back
                // button, so they start level with it.
                let besideButton = hero.size != .medium
                heroTile(hero, isLarge: false)
                    .padding(.horizontal, besideButton ? 52 : 0)
                    .padding(.top, besideButton ? -44 : 2)
            }
            headline(moment == .keepChanging ? "Want more changes?"
                : moment == .ready ? "Your widget is ready." : "Make any widget.", size: 34)
                .padding(.top, compact ? 10 : (hero == nil ? 24 : 13))
            VStack(alignment: .leading, spacing: compact ? 9 : 13) {
                if moment == .keepChanging { changeRow }
                benefitRow(
                    symbol: "iphone",
                    title: "Use it on your Home Screen",
                    detail: hero.map { "\(widgetName($0.design)), there every time you unlock." }
                        ?? "There every time you unlock."
                )
                benefitRow(
                    symbol: "plus.square",
                    title: "\(BuildAllowanceLimit.monthly) builds and changes",
                    detail: "Each month, across all your widgets."
                )
                if moment != .keepChanging { changeRow }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.top, compact ? 8 : 16)
            // The widget gets the spare height first.
            Spacer(minLength: 0).layoutPriority(-1)
        }
    }

    private var changeRow: some View {
        moment == .keepChanging
            ? benefitRow(symbol: "bubble.left", title: "Change it by asking", detail: "Your last request builds first.")
            : benefitRow(symbol: "bubble.left", title: "Change them by asking", detail: "Each successful AI change counts once.")
    }

    /// Coming back: only the widget and one sentence.
    private var returnSection: some View {
        VStack(spacing: 0) {
            if let hero {
                Spacer(minLength: 10).layoutPriority(-1)
                heroTile(hero, isLarge: true)
            }
            Spacer(minLength: 28).layoutPriority(-1)
            headline(returnTitle, size: 40)
            Text(returnDetail)
                .font(theme.body(size: 17))
                .foregroundStyle(theme.textMuted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 300)
                .padding(.top, 8)
            Spacer(minLength: 0).layoutPriority(-1)
        }
    }

    private var returnTitle: String {
        let name = hero.map { widgetName($0.design) }
        if moment == .ended { return "Turn \(name ?? "Sill") back on." }
        return "\(name ?? "Your widget") is waiting."
    }

    private var returnDetail: String {
        if moment == .ended {
            return pauses ? "Your plan ended, so your widgets are paused. They are all still here."
                : "Your plan ended. Your widgets are all still here."
        }
        return "Start \(selectedRow?.trialText != nil ? "your free trial" : "a plan") to put it on your Home Screen and make more."
    }

    /// The paywall may only promise a pause while widgets really pause.
    private var pauses: Bool { WidgetAccessRule.isEnforced || simulation != nil }

    private func widgetName(_ design: WidgetDesign) -> String {
        design.name.isEmpty ? "Your widget" : design.name
    }

    private func benefitRow(symbol: String, title: String, detail: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(theme.accent)
                .frame(width: 27, height: 36)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(theme.body(size: 17).weight(.semibold))
                    .foregroundStyle(theme.text)
                Text(detail)
                    .font(theme.body(size: 15))
                    .foregroundStyle(theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var plansGrid: some View {
        VStack(spacing: 10) {
            ForEach(rows) { row in planTile(row) }
        }
        .transaction(value: message) { transaction in
            // When feedback clears, both tiles must move with checkout, even
            // if one is releasing a press in the same update.
            guard message == nil else { return }
            transaction.animation = nil
            transaction.disablesAnimations = true
        }
    }

    private func planTile(_ row: PaywallPlan.Row) -> some View {
        let selected = row.id == selectedId
        return Button {
            guard !working else { return }
            message = nil
            selectedId = row.id
        } label: {
            planTileBody(row, note: tileNote(row), selected: selected, badge: savingsBadge(row))
            .background {
                let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
                shape.fill(selected ? SillTheme().pearlSelection : theme.surface)
                    .animation(Motion.out(Motion.Duration.fast, reduceMotion: reduceMotion), value: selected)
                    .overlay {
                        shape.strokeBorder(selected ? theme.accent : theme.rule, lineWidth: selected ? 2 : 1)
                            .transaction { $0.animation = nil }
                    }
            }
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(PressButtonStyle(surface: .card))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel(for: row))
        .accessibilityValue(row.trialText ?? row.eligibilityNote ?? "")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("paywall-plan-\(row.period.rawValue)")
    }

    /// Prices keep their StoreKit formatting. When the two columns cannot
    /// fit their natural widths, the price moves below the description.
    private func planTileBody(
        _ row: PaywallPlan.Row, note: String, selected: Bool, badge: String?, purchase: Bool = true
    ) -> some View {
        HStack(spacing: 11) {
            if purchase {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(selected ? theme.accent : theme.textMuted)
                    .contentTransition(.identity)
                    .transaction { $0.animation = nil }
                    .accessibilityHidden(true)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    planName(row, note: note, badge: badge, purchase: purchase).fixedSize()
                    Spacer(minLength: 0)
                    planPrice(row).fixedSize()
                }
                VStack(alignment: .leading, spacing: 6) {
                    planName(row, note: note, badge: badge, purchase: purchase)
                    planPrice(row)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, 15)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 74)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func planName(
        _ row: PaywallPlan.Row, note: String, badge: String?, purchase: Bool
    ) -> some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 6))
        return VStack(alignment: .leading, spacing: 3) {
            layout {
                Text(row.title)
                    .font(theme.body(size: 17).weight(.semibold))
                    .foregroundStyle(theme.text)
                if let badge {
                    Text(badge)
                        .lineLimit(1)
                        .fixedSize()
                        .font(theme.body(size: 11).weight(.semibold))
                        .foregroundStyle(SillTheme().pearlLabel)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(SillTheme().pearlWash, in: Capsule())
                }
            }
            Text(note)
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
                .accessibilityIdentifier(
                    purchase ? (row.isRecommended ? "paywall-trial" : "paywall-trial-\(row.period.rawValue)")
                        : "paywall-plan-note-\(row.period.rawValue)"
                )
        }
    }

    private func planPrice(_ row: PaywallPlan.Row) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(row.price)
                .font(theme.body(size: 21).weight(.semibold).monospacedDigit())
                .foregroundStyle(theme.text)
                .accessibilityIdentifier("paywall-price-\(row.period.rawValue)")
            Text(row.period == .annual ? "/yr" : row.period == .monthly ? "/mo" : row.periodLabel)
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
        }
    }

    private func savingsBadge(_ row: PaywallPlan.Row) -> String? {
        guard let percent = row.savingsPercent, row.savingsBasis == .comparedToMonthly else { return nil }
        return "\(percent)% off"
    }

    private func tileNote(_ row: PaywallPlan.Row) -> String {
        if let monthly = row.monthlyEquivalent {
            let equivalent = "\(monthly) a month"
            return row.trialBadgeText.map { "\(equivalent), \($0)" } ?? equivalent
        }
        if let trial = row.trialBadgeText { return trial }
        return row.period == .annual ? "Billed every year" : "Billed every month"
    }

    private func savingsSummary(for row: PaywallPlan.Row) -> String? {
        guard let percent = row.savingsPercent, let basis = row.savingsBasis else { return nil }
        switch basis {
        case .comparedToMonthly: return "\(percent)% off compared with monthly"
        case .comparedToAnnual: return "\(percent)% off compared with one year"
        }
    }

    private func accessibilityLabel(for row: PaywallPlan.Row) -> String {
        var parts = ["\(row.title)", "\(row.price) \(row.periodLabel)"]
        if let badge = row.badge { parts.append(badge) }
        if let monthly = row.monthlyEquivalent { parts.append("\(monthly) a month") }
        if let savings = savingsSummary(for: row) { parts.append(savings) }
        if let trial = row.trialBadgeText { parts.append(trial) }
        return parts.joined(separator: ", ")
    }

    // MARK: Your plan

    private func planDetail(_ planSwitch: PlanSwitch) -> String {
        guard simulation == nil, let end = billing.entitlementStatus?.cancelledAccessEnd(at: .now) else {
            return planSwitch.activeDetail
        }
        let date = end.formatted(date: .long, time: .shortened)
        let plan = billing.premiumPhase == .trial ? "trial" : "subscription"
        return "\(planSwitch.current.title) \(plan) canceled. Access ends \(date)."
    }

    private func planSwitchLayout(_ planSwitch: PlanSwitch) -> some View {
        VStack(spacing: 0) {
            header
            GeometryReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        headline(billing.premiumPhase == .trial && simulation == nil ? "Your free trial" : "Your plan", size: 34)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 10)
                        Text(planDetail(planSwitch))
                            .font(theme.body(size: 17))
                            .foregroundStyle(theme.textMuted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 6)
                        usageCard.padding(.top, 16)
                        planSwitchGrid(planSwitch)
                            .padding(.top, 20)
                        Spacer(minLength: 12)
                        SillPrimaryButton(title: working ? "Switching…" : planSwitch.actionTitle) {
                            Task { await purchase(planSwitch.next) }
                        }
                        .disabled(working || loading)
                        .accessibilityIdentifier("paywall-purchase")
                        .padding(.top, 22)
                        messageText
                        Text("Apple confirms the change and shows any credit or new date before you switch. Switching does not start a new free trial.")
                            .font(theme.body(size: 13))
                            .foregroundStyle(theme.textMuted)
                            .multilineTextAlignment(.center)
                            .lineSpacing(2.5)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 10)
                            .accessibilityIdentifier("paywall-switch-fine-print")
                        planLinks
                            .padding(.top, 8)
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 24)
                    .frame(maxWidth: 520)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: proxy.size.height, alignment: .top)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
    }

    @ViewBuilder private var usageCard: some View {
        if simulation == nil, isManagingPlan, let allowance {
            if let status = allowance.status, status.isEnforced {
                SillUsageCard(status: status)
            } else if let error = allowance.errorMessage {
                Text(error).foregroundStyle(theme.textMuted)
                Button("Retry usage") { allowance.refresh(billing: billing) }
            }
        }
    }

    private func planSwitchGrid(_ planSwitch: PlanSwitch) -> some View {
        VStack(spacing: 10) {
            planSwitchTile(planSwitch.current, isCurrent: true)
            planSwitchTile(planSwitch.next, isCurrent: false)
        }
    }

    private func planSwitchTile(_ row: PaywallPlan.Row, isCurrent: Bool) -> some View {
        let selected = isCurrent
        let badge = switchBadgeText(for: row, isCurrent: isCurrent)
        let note = isCurrent ? "Active now"
            : row.period == .annual ? "Billed every year" : "Billed every month"
        return planTileBody(row, note: note, selected: selected, badge: badge, purchase: false)
            .background(
                selected ? SillTheme().pearlSelection : Color.clear,
                in: RoundedRectangle(cornerRadius: 20, style: .continuous)
            )
            .background(theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(selected ? theme.accent : theme.rule, lineWidth: selected ? 2 : 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(switchAccessibilityLabel(for: row, isCurrent: isCurrent))
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("paywall-plan-\(row.period.rawValue)")
    }

    private func switchBadgeText(for row: PaywallPlan.Row, isCurrent: Bool) -> String? {
        if isCurrent { return "Current plan" }
        if let percent = row.savingsPercent, row.savingsBasis == .comparedToMonthly {
            return "\(percent)% off"
        }
        return nil
    }

    private var planLinks: some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 24))
        return layout {
            Button { openSubscriptionSettings() } label: { Text("Manage subscription").frame(minHeight: 44) }
                .accessibilityIdentifier("paywall-manage-subscription")
            if let termsURL {
                Button { openURL(termsURL) } label: { Text("Terms").frame(minWidth: 44, minHeight: 44) }
            }
            if let privacyURL {
                Button { openURL(privacyURL) } label: { Text("Privacy").frame(minWidth: 44, minHeight: 44) }
            }
        }
        .font(theme.body(size: 13))
        .foregroundStyle(theme.textMuted)
        .frame(minHeight: 36)
    }

    private func switchAccessibilityLabel(for row: PaywallPlan.Row, isCurrent: Bool) -> String {
        var parts = ["\(row.title)", "\(row.price) \(row.periodLabel)"]
        if let monthly = row.monthlyEquivalent { parts.append("\(monthly) a month") }
        if isCurrent {
            parts.append("Current plan")
            parts.append("Active now")
        } else {
            if let savings = savingsSummary(for: row) { parts.append(savings) }
            parts.append(row.period == .annual ? "Billed every year" : "Billed every month")
        }
        return parts.joined(separator: ", ")
    }

    private func openSubscriptionSettings() {
        if simulation == nil, let customerID, billing.checkoutCustomerID == customerID, billing.isPremium {
            showingCustomerCenter = true
        } else if let url = URL(string: "https://apps.apple.com/account/subscriptions") {
            openURL(url)
        }
    }

    private var unavailableState: some View {
        VStack(spacing: 10) {
            Image(systemName: "bag")
                .font(.system(size: 28))
                .foregroundStyle(theme.textMuted)
                .accessibilityHidden(true)
            Text("Plans are unavailable right now.")
                .font(theme.body(size: 15))
                .foregroundStyle(theme.textMuted)
                .multilineTextAlignment(.center)
            if let message {
                Text(message)
                    .font(theme.body(size: 13))
                    .foregroundStyle(theme.danger)
                    .multilineTextAlignment(.center)
                    .accessibilityFocused($restoreMessageFocused)
                    .id(Self.restoreMessageID)
            }
            Button("Try again") { Task { await load() } }
                .buttonStyle(SecondaryButtonStyle())
                .disabled(loading)
        }
    }

    // MARK: Trial timeline

    private func timelineContent(_ row: PaywallPlan.Row) -> some View {
        let name = hero.map { widgetName($0.design) } ?? "your widgets"

        return VStack(alignment: .leading, spacing: 0) {
            Text("How your free trial works")
                .sillHeadline(size: 38)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 34)

            VStack(alignment: .leading, spacing: 0) {
                timelineStep(
                    symbol: "checkmark",
                    title: "Today",
                    detail: "Put \(name) on your Home Screen and make more. Nothing is charged.",
                    showsLine: true
                )
                if let renewalTitle = row.trialRenewalTitle {
                    timelineStep(
                        symbol: "bell",
                        title: "Before your trial ends",
                        detail: "You can set a reminder after checkout if you allow notifications.",
                        showsLine: true
                    )
                    timelineStep(
                        symbol: "creditcard",
                        title: renewalTitle,
                        detail: timelinePlanCopy(for: row),
                        showsLine: false
                    )
                }
            }
            // The lines between the steps must not stretch on a tall iPhone.
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 48)

            Divider()
                .overlay(theme.rule)
                .padding(.top, 30)

            Text(pauses ? "Without a plan, your widgets pause. They stay saved, and come back when you do."
                : "Without a plan you can't make or change widgets. The ones you have stay saved.")
                .font(theme.body(size: 15))
                .foregroundStyle(theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 24)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func timelineStep(symbol: String, title: String, detail: String, showsLine: Bool) -> some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 0) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(theme.accent)
                    .frame(width: 36, height: 36)
                    .background(theme.accent.opacity(0.10), in: Circle())
                if showsLine {
                    Rectangle()
                        .fill(theme.rule)
                        .frame(width: 1.5)
                        .frame(maxHeight: .infinity)
                        .padding(.vertical, 4)
                }
            }
            .frame(width: 36)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(theme.body(size: 17).weight(.semibold))
                    .foregroundStyle(theme.text)
                Text(detail)
                    .font(theme.body(size: 15))
                    .foregroundStyle(theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.bottom, showsLine ? 28 : 0)
        }
        .accessibilityElement(children: .combine)
    }

    private func timelinePlanCopy(for row: PaywallPlan.Row) -> String {
        let price = row.period == .annual ? row.price : "\(row.price) \(row.periodLabel)"
        return "Your \(row.title.lowercased()) plan starts at \(price). \(trialCancelCopy(for: row.trialPeriod))"
    }

    private func trialCancelCopy(for period: TrialPeriod?) -> String {
        if let days = period?.totalDays, days < 2 {
            return "Cancel before it ends and pay nothing."
        }
        return "Cancel at least a day before and pay nothing."
    }

    // MARK: Premium

    private var premiumState: some View {
        VStack(spacing: 14) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 44))
                .foregroundStyle(theme.positive)
                .accessibilityHidden(true)
            Text("You're premium")
                .font(theme.display(size: 24))
                .foregroundStyle(theme.text)
                .accessibilityAddTraits(.isHeader)
            Text("Everything in the app is unlocked on this Apple ID.")
                .font(theme.body(size: 14))
                .foregroundStyle(theme.textMuted)
                .multilineTextAlignment(.center)
            usageCard
            Button("Manage subscription") { openSubscriptionSettings() }
                .buttonStyle(SecondaryButtonStyle())
            if onPurchased != nil {
                SillPrimaryButton(title: "Continue") {
                    // The first widget may have failed to save after checkout.
                    finish(retry: true)
                }
                .accessibilityIdentifier("paywall-continue")
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }

    // MARK: Footer

    private var restoreButton: some View {
        Button {
            Task { await restore() }
        } label: {
            let title = Text(restoring ? "Restoring…" : "Restore purchases")
            if restoreAbovePlans {
                ZStack {
                    // Keep the same footprint even when only the idle label wraps.
                    if restoring { Text("Restore purchases").hidden() }
                    title
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            } else {
                title
            }
        }
        .buttonStyle(PressButtonStyle())
        .accessibilityIdentifier("paywall-restore")
        .disabled(working)
    }

    @ViewBuilder private var footer: some View {
        if !showsPremium && !isManagingPlan {
            VStack(spacing: 0) {
                if restoreAbovePlans {
                    restoreButton
                        .font(theme.body(size: 13))
                        .foregroundStyle(theme.textMuted)
                        .padding(.vertical, 8)
                }
                if let result = message ?? previousRestoreMessage, !rows.isEmpty {
                    // While the button says Restoring, keep the last result readable.
                    // Reserve only the space if the old message was a checkout error.
                    messageLabel(result, attempts: identicalResults)
                        .opacity(restoring && identicalResults == 0 ? 0 : 1)
                        .accessibilityHidden(restoring)
                        .accessibilityIdentifier("paywall-message")
                        .padding(.bottom, 10)
                        .accessibilityFocused($restoreMessageFocused)
                        .onGeometryChange(for: Bool.self) { geometry in
                            guard let viewport = geometry.bounds(of: .scrollView) else { return false }
                            return viewport.contains(CGRect(origin: .zero, size: geometry.size))
                        } action: { resultVisible = $0 }
                        .id(Self.restoreMessageID)
                }
                if showsPlans, !rows.isEmpty { plansGrid }

                if let row = selectedRow {
                    SillPrimaryButton(title: primaryTitle(for: row)) {
                        primaryAction(row)
                    }
                    .disabled(working || loading)
                    .accessibilityIdentifier("paywall-purchase")
                    .padding(.top, showsPlans && !rows.isEmpty ? 16 : 0)
                }

                if let row = selectedRow, let copy = finePrint(for: row) {
                    Text(copy)
                        .font(theme.body(size: 14))
                        .foregroundStyle(theme.textMuted)
                        .multilineTextAlignment(.center)
                        .lineSpacing(2.5)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 10)
                        .accessibilityIdentifier(
                            row.eligibilityNote != nil ? "paywall-eligibility-note" : "paywall-fine-print"
                        )
                }

                if let onContinueFree, attempted, !loading, rows.isEmpty {
                    Button("Continue without a plan (test build)") { onContinueFree() }
                        .font(theme.body(size: 15).weight(.semibold))
                        .foregroundStyle(theme.accent)
                        .frame(minHeight: 44)
                        .disabled(working)
                        .accessibilityIdentifier("paywall-continue-free")
                        .padding(.top, 10)
                }

                let links = textSize >= .xxLarge
                    ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 18))
                links {
                    if !restoreAbovePlans { restoreButton }
                    if let termsURL {
                        Button { openURL(termsURL) } label: { Text("Terms").frame(minWidth: 44, minHeight: 44) }
                    }
                    if let privacyURL {
                        Button { openURL(privacyURL) } label: { Text("Privacy").frame(minWidth: 44, minHeight: 44) }
                    }
                }
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
                .frame(minHeight: 36)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
    }

    private func primaryTitle(for row: PaywallPlan.Row) -> String {
        if showingTimeline {
            if let period = row.trialPeriod {
                return "Start \(period.lengthAdjective) free trial"
            }
            return "Start free trial"
        }
        return row.trialActionText ?? (moment == .ended ? "Turn it back on" : "Continue")
    }

    private func primaryAction(_ row: PaywallPlan.Row) {
        if showingTimeline {
            Task { await purchase(row) }
            return
        }
        if row.trialText != nil, row.trialPeriod != nil {
            withAnimation(Motion.out(Motion.Duration.standard, reduceMotion: reduceMotion)) {
                showingTimeline = true
                message = nil
            }
        } else {
            Task { await purchase(row) }
        }
    }

    private func sentencePeriod(for row: PaywallPlan.Row) -> String {
        switch row.period {
        case .annual: return "a year"
        case .monthly: return "a month"
        case .lifetime, .other: return row.periodLabel
        }
    }

    private func finePrint(for row: PaywallPlan.Row) -> String? {
        let price = "\(row.price) \(sentencePeriod(for: row))"
        let disclosure = (showingTimeline || moment == .waiting || moment == .ended)
            ? " \(BuildAllowanceCopy.paywallLine)" : ""
        if row.trialText != nil {
            let trial = row.trialPeriod.map { "\($0.durationText) free" } ?? "Free trial"
            return "\(trial), then \(price) until you cancel in Apple settings.\(disclosure)"
        }
        let renews = "\(price). Renews until you cancel in Apple settings.\(disclosure)"
        return row.eligibilityNote.map { "\($0) \(renews)" } ?? renews
    }

    // MARK: Actions

    private func load() async {
        attempted = true
        identicalResults = 0
        if let simulation {
            show(PaywallPlan(packages: simulation.packages))
            showingTimeline = simulation.opens == .timeline
            return
        }
        guard billing.isConfigured else {
            message = BillingError.notConfigured.localizedDescription
            return
        }
        guard !loading, !working else { return }
        loading = true
        defer { loading = false }

        do {
            guard await preparePurchase?() == true, let id = billing.checkoutCustomerID else {
                throw BillingError.identityNotReady
            }
            guard !Task.isCancelled else { return }
            customerID = id
            if billing.isPremium, !managesPlan {
                finish()
                return
            }
            // Refresh eligibility for this customer, even if onboarding prefetched plans.
            try await billing.loadOfferings()
            guard !Task.isCancelled else { return }
            guard billing.checkoutCustomerID == id else { throw BillingError.identityNotReady }
            show(PaywallPlan(packages: billing.packages))
            message = nil
            Telemetry.capture(rows.isEmpty ? SillEvent.storeUnavailable : SillEvent.paywallViewed)
        } catch {
            guard !Task.isCancelled else { return }
            Telemetry.capture(SillEvent.storeUnavailable)
            if let billingError = error as? BillingError,
               billingError == .generic || billingError == .noOffering {
                // The unavailable state already says plans cannot load.
                message = nil
            } else {
                message = error.localizedDescription
            }
        }
    }

    private func show(_ next: PaywallPlan) {
        plan = next
        if isManagingPlan, let planSwitch = next.planSwitch(activeProductId: activeProductId) {
            // The other plan is preselected for switching.
            selectedId = planSwitch.next.id
        } else if !next.subscriptionRows.contains(where: { $0.id == selectedId }) {
            // Yearly comes first.
            selectedId = next.subscriptionRows.first?.id
        }
    }

    private func finish(retry: Bool = false) {
        guard !finished || retry else { return }
        if simulation == nil {
            guard let customerID, billing.checkoutCustomerID == customerID, billing.isPremium else { return }
        }
        finished = true
        if let onPurchased { onPurchased() } else { onClose?() }
    }

    private func purchase(_ row: PaywallPlan.Row) async {
        guard simulation == nil else {
            finish()
            return
        }
        guard !working else { return }
        identicalResults = 0
        await run(purchase: row)
    }

    private func restore() async {
        guard !working else { return }
        let onOffer = showsPlans && !rows.isEmpty
        let prior = onOffer ? message : nil
        if simulation == nil {
            previousRestoreMessage = prior
            await run(purchase: nil)
            previousRestoreMessage = nil
        } else {
            message = BillingError.nothingToRestore.localizedDescription
        }
        guard let message else { return }
        if onOffer {
            identicalResults = prior == message ? identicalResults + 1 : 1
        } else {
            identicalResults = 0
        }
        restoreResultCount += 1
    }

    /// Moves on only when the `sill_pro` entitlement is really active.
    private func run(purchase row: PaywallPlan.Row?) async {
        guard !working else { return }
        working = true
        restoring = row == nil
        message = nil
        defer {
            working = false
            restoring = false
        }
        let presentedID = customerID
        let isRestore = row == nil
        guard await preparePurchase?() == true, let id = billing.checkoutCustomerID,
              presentedID == nil || presentedID == id else {
            message = BillingError.identityNotReady.localizedDescription
            return
        }
        customerID = id
        if billing.isPremium, !managesPlan {
            finish()
            return
        }
        let wasPremium = billing.isPremium
        do {
            if let row {
                Telemetry.capture(SillEvent.purchaseStarted)
                Telemetry.capture(SillMetric.checkout(.init(package: row.packageId)))
                try await billing.purchase(packageId: row.packageId)
            } else {
                Telemetry.capture(SillEvent.restoreStarted)
                try await billing.restore()
            }
            guard billing.checkoutCustomerID == id else { throw BillingError.identityNotReady }
            if billing.isPremium {
                Telemetry.capture(isRestore ? SillEvent.restored : SillEvent.purchaseCompleted)
                if !isRestore, !wasPremium, billing.premiumPhase == .trial {
                    Telemetry.capture(SillEvent.trialStarted)
                }
                finish()
            } else {
                if isRestore { throw BillingError.nothingToRestore }
                Telemetry.capture(SillEvent.purchasePending)
                message = "Your purchase went through, but Sill can't see it yet. Tap Restore purchases in a moment."
            }
        } catch BillingError.cancelled {
            if !isRestore { Telemetry.capture(SillEvent.purchaseCancelled) }
        } catch {
            if isRestore {
                let empty = error as? BillingError == .nothingToRestore
                Telemetry.capture(empty ? SillEvent.restoreEmpty : SillEvent.restoreFailed)
                message = empty ? BillingError.nothingToRestore.localizedDescription
                    : "Couldn't restore purchases. Please try again."
            } else {
                Telemetry.capture(error as? BillingError == .pending ? SillEvent.purchasePending : SillEvent.purchaseFailed)
                message = error.localizedDescription
            }
        }
    }
}
