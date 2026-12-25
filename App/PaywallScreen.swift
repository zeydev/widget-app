import BillingKit
import DesignKit
import SharedStore
import SwiftUI
import WidgetCore

/// The Developer menu's pretend store. Nothing is bought and nothing unlocks;
/// it only shows what the paywall looks like in each case.
struct PaywallSimulation: Equatable {
    /// Screens that otherwise need a tap on a purchase button first.
    enum Screen { case timeline, placement }

    var trialUsed = false
    var opens: Screen? = nil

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
    /// Called after a purchase or restore activates premium. When nil,
    /// success closes like the settings sheet always did.
    var onPurchased: (() -> Void)? = nil
    /// A way on for test builds with no store. Never set in App Store builds.
    var onContinueFree: (() -> Void)? = nil
    var closeSymbol: String = "xmark"
    /// Optional pre-purchase hook so the store sees the device's Supabase user.
    var preparePurchase: (() async -> Void)? = nil
    var simulation: PaywallSimulation? = nil

    @Environment(\.theme) private var theme
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var plan: PaywallPlan?
    @State private var selectedId: String?
    @State private var loading = false
    @State private var attempted = false
    @State private var working = false
    @State private var restoring = false
    @State private var message: String?
    @State private var showingTimeline = false

    private var rows: [PaywallPlan.Row] { plan?.subscriptionRows ?? [] }
    private var selectedRow: PaywallPlan.Row? { rows.first { $0.id == selectedId } }
    private var offersTrial: Bool { rows.contains { $0.trialText != nil } }
    /// While a purchase finishes the flow moves on by itself, without this
    /// screen flashing in between.
    private var showsPremium: Bool { simulation == nil && billing.isPremium && !working }
    private var showsPlans: Bool { !showsPremium && !showingTimeline }

    var body: some View {
        Group {
            if textSize.isAccessibilitySize {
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
                            .padding(.bottom, 12)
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
        .interactiveDismissDisabled(working)
        .task { await load() }
        // Approved later, for example by a parent (Ask to Buy).
        .onChange(of: billing.isPremium) { _, isPremium in
            if isPremium, !working, simulation == nil { finish() }
        }
    }

    @ViewBuilder private var mainContent: some View {
        if showsPremium {
            premiumState
        } else if showingTimeline, let row = selectedRow {
            timelineContent(row)
        } else {
            plansContent
        }
    }

    @ViewBuilder private var paywallBackground: some View {
        if showingTimeline {
            theme.surface
        } else {
            SillWidgetGlowBackground(design: hero?.design, size: hero?.size)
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
                messageText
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
            Text(message)
                .font(theme.body(size: 13))
                .foregroundStyle(theme.danger)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.top, 10)
                .accessibilityIdentifier("paywall-message")
        }
    }

    private func heroTile(_ hero: Hero, isLarge: Bool) -> some View {
        let width: CGFloat = switch hero.size {
        case .small: isLarge ? 190 : 156
        case .medium: isLarge ? 345 : 364
        // The same height as small, so every size keeps room for three lines.
        case .large: isLarge ? 182 : 149
        }
        return SillWidgetTile(
            design: hero.design, size: hero.size, weather: hero.weather,
            health: hero.health, web: hero.web, phone: hero.phone, state: hero.state
        )
        .frame(maxWidth: width)
        .shadow(color: .black.opacity(0.18), radius: 16, x: 0, y: 10)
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
        VStack(spacing: 0) {
            if let hero {
                heroTile(hero, isLarge: false)
                    .padding(.horizontal, 8)
                    .padding(.top, 12)
            }
            headline(moment == .keepChanging ? "Keep changing it."
                : moment == .ready ? "Your widget is ready." : "Make any widget.")
                .padding(.top, hero == nil ? 24 : 18)
            VStack(alignment: .leading, spacing: 18) {
                if moment == .keepChanging { changeRow }
                benefitRow(
                    symbol: "iphone",
                    title: "Use it on your Home Screen",
                    detail: hero.map { "\(widgetName($0.design)), there every time you unlock." }
                        ?? "There every time you unlock."
                )
                benefitRow(
                    symbol: "plus.square",
                    title: "Make more widgets",
                    detail: "Any idea you can describe."
                )
                if moment != .keepChanging { changeRow }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.top, 16)
            Spacer(minLength: 0)
        }
    }

    private var changeRow: some View {
        moment == .keepChanging
            ? benefitRow(symbol: "bubble.left", title: "Change it by asking", detail: "Your last request builds first.")
            : benefitRow(symbol: "bubble.left", title: "Change them by asking", detail: "Colors, words and layout.")
    }

    /// Coming back: only the widget and one sentence.
    private var returnSection: some View {
        VStack(spacing: 0) {
            if let hero {
                Spacer(minLength: 10)
                heroTile(hero, isLarge: true)
            }
            Spacer(minLength: 28)
            headline(returnTitle, size: 40)
            Text(returnDetail)
                .font(theme.body(size: 17))
                .foregroundStyle(theme.textMuted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 300)
                .padding(.top, 8)
            Spacer(minLength: 0)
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
        return "Start \(offersTrial ? "your free trial" : "a plan") to put it on your Home Screen and make more."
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
                .frame(width: 42, height: 42)
                .background(theme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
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
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 20)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            ForEach(rows) { row in planTile(row) }
        }
        // Room for the badge on the border.
        .padding(.top, 11)
    }

    private func planTile(_ row: PaywallPlan.Row) -> some View {
        let selected = row.id == selectedId
        return Button {
            guard !working else { return }
            message = nil
            withAnimation(Motion.out(Motion.Duration.fast, reduceMotion: reduceMotion)) {
                selectedId = row.id
            }
        } label: {
            VStack(spacing: 0) {
                Text(row.title)
                    .font(theme.body(size: 15).weight(.semibold))
                    .foregroundStyle(theme.text)
                Text(row.price)
                    .font(theme.body(size: 28).weight(.bold).monospacedDigit())
                    .foregroundStyle(theme.text)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .padding(.top, 6)
                    .accessibilityIdentifier("paywall-price-\(row.period.rawValue)")
                Group {
                    Text(row.periodLabel)
                    if let monthly = row.monthlyEquivalent {
                        Text("\(monthly) a month")
                    } else if !textSize.isAccessibilitySize {
                        // Keep the note on the same baseline as the yearly
                        // tile without borrowing a line from the price block.
                        Text(" ").accessibilityHidden(true)
                    }
                }
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
                .minimumScaleFactor(0.8)
                .lineLimit(textSize.isAccessibilitySize ? nil : 1)
                Spacer(minLength: 6)
                Text(tileNote(row))
                    .font(theme.body(size: 13))
                    .foregroundStyle(theme.textMuted)
                    .minimumScaleFactor(0.8)
                    .lineLimit(textSize.isAccessibilitySize ? nil : 1)
                    .accessibilityIdentifier(row.isRecommended ? "paywall-trial" : "paywall-trial-\(row.period.rawValue)")
            }
            .multilineTextAlignment(.center)
            .padding(.top, 26)
            .padding(.horizontal, 14)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, minHeight: 162)
            .fixedSize(horizontal: false, vertical: true)
            .background(
                selected ? theme.accent.opacity(0.09) : .clear,
                in: RoundedRectangle(cornerRadius: 20, style: .continuous)
            )
            .background(theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(selected ? theme.accent : theme.rule, lineWidth: selected ? 2 : 1)
            }
            .overlay { savingsPill(row) }
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(PressButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel(for: row))
        .accessibilityValue(row.trialText ?? row.eligibilityNote ?? "")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("paywall-plan-\(row.period.rawValue)")
    }

    /// Centered on the border, with the title set low enough to leave a clear gap.
    @ViewBuilder private func savingsPill(_ row: PaywallPlan.Row) -> some View {
        if let percent = row.savingsPercent, row.savingsBasis == .comparedToMonthly {
            GeometryReader { proxy in
                Text("\(percent)% off")
                    .font(theme.body(size: 11).weight(.semibold))
                    .foregroundStyle(theme.accent)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 22)
                    .background(theme.surface, in: Capsule())
                    .overlay { Capsule().strokeBorder(theme.accent, lineWidth: 1) }
                    .fixedSize()
                    .position(x: proxy.size.width / 2, y: 0)
            }
            .accessibilityHidden(true)
        }
    }

    private func tileNote(_ row: PaywallPlan.Row) -> String {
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
            }
            Button("Try again") { Task { await load() } }
                .buttonStyle(SecondaryButtonStyle())
                .disabled(loading)
        }
    }

    // MARK: Trial timeline

    private func timelineContent(_ row: PaywallPlan.Row) -> some View {
        let now = Date.now
        let calendar = Calendar.current
        let endDate = row.trialPeriod?.endDate(from: now, calendar: calendar)
        let reminderDate = row.trialPeriod?.reminderDate(from: now, calendar: calendar)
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
                if let reminderDate {
                    timelineStep(
                        symbol: "bell",
                        title: timelineDate(reminderDate),
                        detail: "We remind you that the trial is ending, if you allow notifications.",
                        showsLine: true
                    )
                }
                if let endDate {
                    timelineStep(
                        symbol: "creditcard",
                        title: timelineDate(endDate),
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

            messageText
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

    private func timelineDate(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide).month(.wide).day())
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
            Button("Manage subscription") {
                if let url = URL(string: "https://apps.apple.com/account/subscriptions") {
                    openURL(url)
                }
            }
            .buttonStyle(SecondaryButtonStyle())
            if onPurchased != nil {
                SillPrimaryButton(title: "Continue") {
                    finish()
                }
                .accessibilityIdentifier("paywall-continue")
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }

    // MARK: Footer

    @ViewBuilder private var footer: some View {
        if !showsPremium {
            VStack(spacing: 0) {
                if showsPlans, !rows.isEmpty { plansGrid }

                if let row = selectedRow {
                    SillPrimaryButton(title: primaryTitle(for: row)) {
                        primaryAction(row)
                    }
                    .disabled(working || loading)
                    .accessibilityIdentifier("paywall-purchase")
                    .padding(.top, showsPlans && !rows.isEmpty ? 20 : 0)
                }

                if let row = selectedRow, let copy = finePrint(for: row) {
                    Text(copy)
                        .font(theme.body(size: 13))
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

                HStack(spacing: 24) {
                    Button(restoring ? "Restoring…" : "Restore purchases") {
                        Task { await restore() }
                    }
                    .accessibilityIdentifier("paywall-restore")
                    .disabled(working)
                    if let termsURL {
                        Button("Terms") { openURL(termsURL) }
                    }
                    if let privacyURL {
                        Button("Privacy") { openURL(privacyURL) }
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
        if row.trialText != nil {
            let trial = row.trialPeriod.map { "\($0.durationText) free" } ?? "Free trial"
            return "\(trial), then \(price) until you cancel in Apple settings. \(BuildAllowanceCopy.paywallLine)"
        }
        let renews = "\(price). \(BuildAllowanceCopy.paywallLine) Renews until you cancel in Apple settings."
        return row.eligibilityNote.map { "\($0) \(renews)" } ?? renews
    }

    // MARK: Actions

    private func load() async {
        attempted = true
        if let simulation {
            show(PaywallPlan(packages: simulation.packages))
            showingTimeline = simulation.opens == .timeline
            return
        }
        guard billing.isConfigured else {
            message = BillingError.notConfigured.localizedDescription
            return
        }
        guard !loading else { return }
        loading = true
        defer { loading = false }

        do {
            if billing.packages.isEmpty {
                try await billing.loadOfferings()
            }
            show(PaywallPlan(packages: billing.packages))
            message = nil
        } catch {
            message = error.localizedDescription
        }
    }

    private func show(_ next: PaywallPlan) {
        plan = next
        if !next.subscriptionRows.contains(where: { $0.id == selectedId }) {
            // Yearly comes first.
            selectedId = next.subscriptionRows.first?.id
        }
    }

    private func finish() {
        if let onPurchased { onPurchased() } else { onClose?() }
    }

    private func purchase(_ row: PaywallPlan.Row) async {
        guard simulation == nil else {
            finish()
            return
        }
        await run {
            try await billing.purchase(packageId: row.packageId)
        }
    }

    private func restore() async {
        guard simulation == nil else {
            message = BillingError.nothingToRestore.localizedDescription
            return
        }
        restoring = true
        defer { restoring = false }
        await run { try await billing.restore() }
    }

    /// Moves on only when the `premium` entitlement is really active.
    private func run(_ action: () async throws -> Void) async {
        guard !working else { return }
        working = true
        message = nil
        defer { working = false }
        await preparePurchase?()
        do {
            try await action()
            if billing.isPremium {
                finish()
            } else {
                message = "Your purchase went through, but Sill can't see it yet. Tap Restore purchases in a moment."
            }
        } catch BillingError.cancelled {
            // The user backed out of the App Store sheet. Nothing to say.
        } catch {
            message = error.localizedDescription
        }
    }
}
