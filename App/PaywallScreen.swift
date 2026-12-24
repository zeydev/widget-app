import BillingKit
import DesignKit
import SharedStore
import SwiftUI
import WidgetCore

/// A real paywall on top of `BillingService`, in the approved two-tile layout.
///
/// It renders `PaywallPlan`, which owns the ordering, trial copy rules,
/// savings, and monthly equivalent, so this view never decides that a plan is
/// cheaper or that a trial exists. Premium still comes only from
/// `BillingService.isPremium`.
struct PaywallScreen: View {
    /// Optional widget context for the onboarding paywall. Settings presents
    /// the same paywall without a hero.
    struct Hero {
        let design: WidgetDesign
        let size: WidgetSize
        var weather: WeatherData? = nil
        var health: HealthData? = nil
        var web: [String: JSONValue]? = nil
        var phone = PhoneValues()
        var state: WidgetInteractionState? = nil
    }

    let billing: BillingService
    let privacyURL: URL?
    let termsURL: URL?
    let onClose: () -> Void
    var hero: Hero? = nil
    /// Called after a purchase or restore activates premium. When nil,
    /// success closes like the settings sheet always did.
    var onPurchased: (() -> Void)? = nil
    /// Onboarding's clear free path. Settings leaves this nil and uses Close.
    var onContinueFree: (() -> Void)? = nil
    var closeSymbol: String = "xmark"
    /// Optional pre-purchase hook so the store sees the device's Supabase user.
    var preparePurchase: (() async -> Void)? = nil

    @Environment(\.theme) private var theme
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var plan: PaywallPlan?
    @State private var selectedId: String?
    @State private var loading = false
    @State private var attempted = false
    @State private var working = false
    @State private var message: String?
    @State private var showingTimeline = false

    private var selectedRow: PaywallPlan.Row? {
        plan?.rows.first { $0.id == selectedId }
    }

    private var planColumns: [GridItem] {
        let count = textSize.isAccessibilitySize ? 1 : 2
        return Array(repeating: GridItem(.flexible(), spacing: 12), count: count)
    }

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
                    .padding(.bottom, 18)
                }
            } else {
                VStack(spacing: 0) {
                    ScrollView {
                        VStack(spacing: 0) {
                            header
                            mainContent
                        }
                        .frame(maxWidth: 520)
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 12)
                    }
                    footer
                        .frame(maxWidth: 520)
                        .frame(maxWidth: .infinity)
                        .background(theme.background.opacity(0.98))
                }
            }
        }
        .background(paywallBackground.ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("paywall")
        .interactiveDismissDisabled(working)
        .task { await load() }
    }

    @ViewBuilder private var mainContent: some View {
        if billing.isPremium {
            premiumState
        } else if showingTimeline, let row = selectedRow {
            timelineContent(row)
        } else {
            plansContent
        }
    }

    private var paywallBackground: some View {
        LinearGradient(
            colors: [theme.accent.opacity(0.07), theme.background],
            startPoint: .top,
            endPoint: .center
        )
        .background(theme.background)
    }

    // MARK: Header

    private var header: some View {
        HStack {
            SillRoundButton(
                symbol: showingTimeline ? "chevron.left" : closeSymbol,
                label: showingTimeline ? "Back to plans" : "Close"
            ) {
                if showingTimeline {
                    withAnimation(Motion.out(Motion.Duration.standard, reduceMotion: reduceMotion)) {
                        showingTimeline = false
                        message = nil
                    }
                } else {
                    onClose()
                }
            }
            .disabled(working)
            .accessibilityIdentifier("paywall-close")
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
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
        } else if let plan, !plan.isEmpty {
            VStack(spacing: 18) {
                if let hero {
                    heroSection(hero)
                } else {
                    settingsHeader
                }
                plansGrid(plan)
                if let message {
                    Text(message)
                        .font(theme.body(size: 13))
                        .foregroundStyle(theme.danger)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("paywall-message")
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 14)
        } else {
            unavailableState
                .padding(.horizontal, 24)
                .padding(.vertical, 70)
        }
    }

    private var settingsHeader: some View {
        VStack(spacing: 5) {
            Text("Go premium")
                .font(theme.display(size: 30))
                .foregroundStyle(theme.text)
                .accessibilityAddTraits(.isHeader)
            Text("One purchase, every device.")
                .font(theme.body(size: 15))
                .foregroundStyle(theme.textMuted)
            Text(BuildAllowanceCopy.paywallLine)
                .font(theme.body(size: 12))
                .foregroundStyle(theme.textMuted)
        }
        .multilineTextAlignment(.center)
        .padding(.top, 8)
    }

    private func heroSection(_ hero: Hero) -> some View {
        VStack(spacing: 14) {
            SillWidgetTile(
                design: hero.design,
                size: hero.size,
                weather: hero.weather,
                health: hero.health,
                web: hero.web,
                phone: hero.phone,
                state: hero.state
            )
            .frame(maxWidth: hero.size == .small ? 190 : 340)
            .shadow(color: .black.opacity(0.16), radius: 18, x: 0, y: 10)
            .padding(.top, 4)

            Text("Your widget is ready.")
                .font(theme.display(size: 30))
                .foregroundStyle(theme.text)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)

            VStack(alignment: .leading, spacing: 14) {
                benefitRow(
                    symbol: "iphone",
                    title: "Use it on your Home Screen",
                    detail: "\(widgetName(hero.design)), there every time you unlock."
                )
                benefitRow(
                    symbol: "plus.square",
                    title: "Make more widgets",
                    detail: "Any idea you can describe."
                )
                benefitRow(
                    symbol: "bubble.left",
                    title: "Change them by asking",
                    detail: "Colors, words and layout."
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 2)
        }
    }

    private func widgetName(_ design: WidgetDesign) -> String {
        design.name.isEmpty ? "Your widget" : design.name
    }

    private func benefitRow(symbol: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(theme.accent)
                .frame(width: 40, height: 40)
                .background(theme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(theme.body(size: 16).weight(.semibold))
                    .foregroundStyle(theme.text)
                Text(detail)
                    .font(theme.body(size: 14))
                    .foregroundStyle(theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func plansGrid(_ plan: PaywallPlan) -> some View {
        LazyVGrid(columns: planColumns, spacing: 20) {
            ForEach(plan.rows) { row in
                planTile(row)
            }
        }
        .padding(.top, 8)
        .padding(.horizontal, 2)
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
            VStack(spacing: 3) {
                Text(row.title)
                    .font(theme.body(size: 17).weight(.semibold))
                    .foregroundStyle(theme.text)
                Text(row.price)
                    .font(theme.body(size: 30).weight(.bold).monospacedDigit())
                    .foregroundStyle(theme.text)
                    .minimumScaleFactor(0.65)
                    .lineLimit(1)
                    .accessibilityIdentifier("paywall-price-\(row.period.rawValue)")
                if !row.periodLabel.isEmpty {
                    Text(row.periodLabel)
                        .font(theme.body(size: 13))
                        .foregroundStyle(theme.textMuted)
                }
                if let monthly = row.monthlyEquivalent {
                    Text("\(monthly) a month")
                        .font(theme.body(size: 13))
                        .foregroundStyle(theme.textMuted)
                        .minimumScaleFactor(0.8)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                if let trial = row.trialBadgeText {
                    Text(trial)
                        .font(theme.body(size: 13).weight(.medium))
                        .foregroundStyle(theme.text)
                        .accessibilityIdentifier(
                            row.isRecommended ? "paywall-trial" : "paywall-trial-\(row.period.rawValue)"
                        )
                } else if row.eligibilityNote != nil {
                    Text("Trial at checkout")
                        .font(theme.body(size: 12))
                        .foregroundStyle(theme.textMuted)
                }
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 10)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity, minHeight: 166)
            .background(
                selected ? theme.accent.opacity(0.10) : theme.surface,
                in: RoundedRectangle(cornerRadius: 20, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(
                        selected ? theme.accent : theme.rule,
                        lineWidth: selected ? 2 : 1
                    )
            }
            .overlay(alignment: .top) {
                if let percent = row.savingsPercent,
                   row.savingsBasis == .comparedToMonthly {
                    Text("\(percent)% off")
                        .font(theme.body(size: 12).weight(.semibold))
                        .foregroundStyle(theme.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(theme.surface, in: Capsule())
                        .overlay {
                            Capsule().stroke(theme.accent, lineWidth: 1.5)
                        }
                        .offset(y: -11)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(PressButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(row.title), \(row.price) \(row.periodLabel)")
        .accessibilityValue(row.trialText ?? row.eligibilityNote ?? "")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("paywall-plan-\(row.period.rawValue)")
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
        let name = hero.map { widgetName($0.design) } ?? "your widget"

        return VStack(alignment: .leading, spacing: 22) {
            Text("How your free trial works")
                .font(theme.display(size: 30))
                .foregroundStyle(theme.text)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 18)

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
                        detail: "Your \(row.title.lowercased()) plan starts at \(row.price) \(row.periodLabel). Cancel at least a day before and pay nothing.",
                        showsLine: false
                    )
                }
            }

            Divider()
                .overlay(theme.rule)

            Text("Without a plan, your widgets pause. They stay saved, and come back when you do.")
                .font(theme.body(size: 15))
                .foregroundStyle(theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)

            if let message {
                Text(message)
                    .font(theme.body(size: 13))
                    .foregroundStyle(theme.danger)
                    .accessibilityIdentifier("paywall-message")
            }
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
            .padding(.bottom, showsLine ? 22 : 0)
        }
        .accessibilityElement(children: .combine)
    }

    private func timelineDate(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide).month(.wide).day())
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
                    if let onPurchased { onPurchased() } else { onClose() }
                }
                .accessibilityIdentifier("paywall-continue")
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }

    // MARK: Footer

    @ViewBuilder private var footer: some View {
        if !billing.isPremium {
            VStack(spacing: 10) {
                if let row = selectedRow {
                    SillPrimaryButton(title: primaryTitle(for: row)) {
                        primaryAction(row)
                    }
                    .disabled(working || loading)
                    .accessibilityIdentifier("paywall-purchase")
                }

                if let row = selectedRow, let copy = finePrint(for: row) {
                    Text(copy)
                        .font(theme.body(size: 12))
                        .foregroundStyle(theme.textMuted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier(
                            row.eligibilityNote != nil ? "paywall-eligibility-note" : "paywall-fine-print"
                        )
                }

                if let onContinueFree {
                    Button("Continue free") { onContinueFree() }
                        .font(theme.body(size: 15).weight(.semibold))
                        .foregroundStyle(theme.accent)
                        .frame(minHeight: 44)
                        .disabled(working)
                        .accessibilityIdentifier("paywall-continue-free")
                }

                HStack(spacing: 18) {
                    Button(working ? "Restoring…" : "Restore purchases") {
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
                .font(theme.body(size: 12).weight(.semibold))
                .foregroundStyle(theme.textMuted)
                .frame(minHeight: 36)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 6)
        }
    }

    private func primaryTitle(for row: PaywallPlan.Row) -> String {
        if showingTimeline {
            if let period = row.trialPeriod {
                return "Start \(period.lengthAdjective) free trial"
            }
            return "Start free trial"
        }
        return row.trialActionText ?? "Continue"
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

    private func finePrint(for row: PaywallPlan.Row) -> String? {
        if let period = row.trialPeriod, row.trialText != nil {
            return "\(period.durationText) free, then \(row.price) \(row.periodLabel). \(BuildAllowanceCopy.paywallLine) Cancel anytime in Apple settings."
        }
        if let note = row.eligibilityNote {
            return "\(note) \(BuildAllowanceCopy.paywallLine)"
        }
        if row.trialText != nil {
            return "Includes a free trial. Then \(row.price) \(row.periodLabel). \(BuildAllowanceCopy.paywallLine) Cancel anytime in Apple settings."
        }
        if row.period == .lifetime {
            return "\(row.price), one time. No subscription. \(BuildAllowanceCopy.paywallLine) Terms and privacy are below."
        }
        return "Billed today at \(row.price) \(row.periodLabel). Renews automatically. Cancel anytime in Apple settings. \(BuildAllowanceCopy.paywallLine)"
    }

    // MARK: Actions

    private func load() async {
        attempted = true
        guard billing.isConfigured else {
            message = "Subscriptions are not configured yet. Add the RevenueCat key."
            return
        }
        guard !loading else { return }
        loading = true
        defer { loading = false }

        do {
            if billing.packages.isEmpty {
                try await billing.loadOfferings()
            }
            let next = PaywallPlan(packages: billing.packages)
            plan = next
            if selectedId == nil || next.rows.first(where: { $0.id == selectedId }) == nil {
                selectedId = next.recommendedRow?.id ?? next.rows.first?.id
            }
            message = nil
        } catch {
            message = error.localizedDescription
        }
    }

    private func purchase(_ row: PaywallPlan.Row) async {
        guard !working else { return }
        working = true
        message = nil
        defer { working = false }
        await preparePurchase?()

        do {
            try await billing.purchase(packageId: row.packageId)
            if let onPurchased {
                onPurchased()
            } else {
                onClose()
            }
        } catch BillingError.cancelled {
            // The user backed out of the App Store sheet. Nothing to say.
        } catch BillingError.pending {
            message = BillingError.pending.localizedDescription
        } catch {
            message = error.localizedDescription
        }
    }

    private func restore() async {
        guard !working else { return }
        working = true
        message = nil
        defer { working = false }
        await preparePurchase?()

        do {
            try await billing.restore()
            if let onPurchased {
                onPurchased()
            } else {
                onClose()
            }
        } catch BillingError.nothingToRestore {
            message = BillingError.nothingToRestore.localizedDescription
        } catch BillingError.cancelled {
        } catch {
            message = error.localizedDescription
        }
    }
}
