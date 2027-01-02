import BillingKit
import DesignKit
import SwiftUI
import UIKit

extension View {
    /// Shows a verified change of plan once, at the top of the screen.
    /// - Parameter isCovered: True while a sheet or onboarding hides this view,
    ///   so a message does not count as seen.
    func sillPlanNotice(isCovered: Bool) -> some View {
        modifier(SillPlanNoticeModifier(isCovered: isCovered))
    }
}

/// The library can also present a file picker or a draft confirmation.
struct SillPlanNoticeCovered: PreferenceKey {
    static let defaultValue = false

    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = nextValue() || value
    }
}

private struct SillPlanNoticeModifier: ViewModifier {
    let isCovered: Bool

    @Environment(SillPlanCenter.self) private var plan: SillPlanCenter?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Environment(\.scenePhase) private var phase
    @State private var childPresented = false

    private var notice: PlanNotice? {
        // The permission prompt briefly makes the scene inactive. Keep the
        // card mounted so it can display the result when the prompt closes.
        guard phase != .background, !isCovered, !childPresented else { return nil }
        return plan?.visibleNotice
    }

    private var transition: AnyTransition {
        reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity)
    }

    func body(content: Content) -> some View {
        content
            .onPreferenceChange(SillPlanNoticeCovered.self) { childPresented = $0 }
            .overlay(alignment: .top) {
                ZStack {
                    if let plan, let notice {
                        SillPlanNoticeCard(notice: notice, plan: plan)
                            .transition(transition)
                    }
                }
                .animation(Motion.out(Motion.Duration.standard, reduceMotion: reduceMotion), value: notice)
            }
    }
}

// Private UI-test fixture. Use a fresh ledger and no configured billing service.
struct Notice56Host: View {
    @State private var plan = SillPlanCenter()
    @State private var ledger = PlanNoticeLedger(defaults: UserDefaults(suiteName: UUID().uuidString)!)
    private let feedback = ProcessInfo.processInfo.arguments.contains("-feedback56")

    var body: some View {
        SillTheme().grouped
            .frame(width: 320, height: 340)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Available area")
            .accessibilityIdentifier("notice56-area")
            .overlay(alignment: .top) {
                ZStack {
                    if let notice = ledger.notice {
                        SillPlanNoticeCard(notice: notice, plan: plan, probe: ledger, feedback: feedback)
                            .background {
                                Color.clear.accessibilityElement(children: .ignore)
                                    .accessibilityLabel("Notice bounds")
                                    .accessibilityIdentifier("notice56-bounds")
                            }
                    } else {
                        Text("Closed").accessibilityIdentifier("notice56-closed")
                    }
                }
            }
            .overlay { Rectangle().strokeBorder(.orange).allowsHitTesting(false) }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .onAppear {
                ledger.observe(.trial(end: Date(timeIntervalSince1970: 1_916_654_400), renewal: .renews))
            }
    }
}

private struct SillPlanNoticeCard: View {
    let notice: PlanNotice
    let plan: SillPlanCenter
    var probe: PlanNoticeLedger? = nil
    var feedback = false
    private var ledger: PlanNoticeLedger { probe ?? plan.notices }

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var phase
    @State private var busy = false
    @State private var result: String?

    private var offersReminder: Bool {
        guard case .trialStarted = notice.kind else { return false }
        return probe == nil ? plan.offersReminder : !feedback
    }

    private var detail: String? { result ?? notice.detail(date: SillPlanCenter.dateText) }

    /// A question waits for an answer, and VoiceOver needs time to get here.
    private var staysOpen: Bool { offersReminder || busy || voiceOver || phase != .active }

    private var message: some View {
        VStack(alignment: .leading, spacing: 4) {
            VStack(alignment: .leading, spacing: 4) {
                Text(notice.title)
                    .font(theme.body(size: 16).weight(.semibold))
                    .foregroundStyle(theme.text)
                if let detail {
                    Text(detail)
                        .font(theme.body(size: 15))
                        .foregroundStyle(theme.textMuted)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("plan-notice")
            if offersReminder {
                Button { Task { await remind() } } label: {
                    Text("Remind me before it ends")
                        .font(theme.body(size: 15).weight(.semibold))
                        .foregroundStyle(theme.accent)
                        .multilineTextAlignment(.leading)
                        .frame(minHeight: 44)
                }
                .disabled(busy)
                .accessibilityIdentifier("plan-notice-remind")
            }
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ViewThatFits(in: .vertical) {
                message
                ScrollView {
                    message
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.trailing, 6) // Leave room for the scroll indicator.
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { ledger.dismiss() } label: {
                Image(systemName: "xmark")
                    .font(theme.body(size: 14).weight(.semibold))
                    .foregroundStyle(theme.textMuted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Close message")
            .accessibilityIdentifier("plan-notice-close")
            .padding(.top, -10)
            .padding(.trailing, -10)
        }
        .padding(16)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(theme.rule, lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.14), radius: 16, x: 0, y: 8)
        .frame(maxWidth: 520)
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .onChange(of: notice, initial: true) { _, notice in
            result = feedback ? "Sill couldn't check your plan just now. You can set the reminder later in Sill's Settings." : nil
            ledger.markShown()
            announce([notice.title, notice.detail(date: SillPlanCenter.dateText)])
        }
        .task(id: "\(notice.title) \(staysOpen) \(result ?? "")") {
            guard probe == nil, !staysOpen else { return }
            do { try await Task.sleep(for: .seconds(10)) } catch { return }
            ledger.dismiss()
        }
    }

    private func remind() async {
        guard probe == nil, !busy else { return }
        busy = true
        defer { busy = false }
        let text: String
        switch await plan.requestReminder() {
        case let .scheduled(date):
            text = "We'll remind you on \(SillPlanCenter.dateText(date))."
        case .blocked:
            text = "Notifications are off for Sill. You can turn them on in iPhone Settings."
        case .alreadySent:
            text = "This trial's reminder time has already passed."
        case .unverified:
            text = "Sill couldn't check your plan just now. You can set the reminder later in Sill's Settings."
        case .idle, .scheduleFailed, .cancelFailed:
            text = "The reminder couldn't be set. Try again in Sill's Settings."
        }
        result = text
        announce([text])
    }

    private func announce(_ parts: [String?]) {
        UIAccessibility.post(
            notification: .announcement, argument: parts.compactMap { $0 }.joined(separator: ". ")
        )
    }
}

/// Settings rows under "Your plan": what is verified about the plan, and the
/// trial reminder choice.
struct SillPlanSettingsRows: View {
    @Environment(SillPlanCenter.self) private var plan: SillPlanCenter?
    @Environment(\.theme) private var theme
    @Environment(\.openURL) private var openURL
    @State private var busy = false

    var body: some View {
        if let plan {
            if let summary = plan.summary {
                note(summary)
                    .accessibilityIdentifier("settings-plan-status")
            }
            if plan.showsReminderChoice {
                Toggle("Remind me before my trial ends", isOn: wanted(plan))
                    .disabled(busy)
                    .accessibilityIdentifier("settings-trial-reminder")
            }
            reminderStatus(plan)
        }
    }

    @ViewBuilder private func reminderStatus(_ plan: SillPlanCenter) -> some View {
        switch plan.reminder.outcome {
        case .idle, .unverified:
            EmptyView()
        case let .scheduled(date):
            if showsStatus(plan) { note("Reminder set for \(SillPlanCenter.dateText(date)).") }
        case .alreadySent:
            if showsStatus(plan) { note("This trial's reminder time has already passed.") }
        case .blocked:
            if showsStatus(plan) {
                note("This reminder can't arrive while notifications are off for Sill.")
                Button("Turn on in iPhone Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .foregroundStyle(theme.accent)
            }
        case .scheduleFailed:
            if showsStatus(plan) {
                note("The reminder couldn't be set.")
                retry(plan)
            }
        case .cancelFailed:
            note("An old trial reminder couldn't be removed, so it may still arrive.")
            retry(plan)
        }
    }

    /// While the plan is unverified only a failed removal is worth showing.
    private func showsStatus(_ plan: SillPlanCenter) -> Bool {
        plan.isVerified && plan.showsReminderChoice
    }

    private func retry(_ plan: SillPlanCenter) -> some View {
        Button("Try again") { run { await plan.retryReminder() } }
            .foregroundStyle(theme.accent)
            .disabled(busy)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(theme.body(size: 15))
            .foregroundStyle(theme.textMuted)
    }

    private func wanted(_ plan: SillPlanCenter) -> Binding<Bool> {
        Binding(
            get: { plan.reminder.choice == .on },
            set: { isOn in
                run {
                    if isOn { _ = await plan.requestReminder() } else { await plan.declineReminder() }
                }
            }
        )
    }

    private func run(_ work: @escaping @MainActor () async -> Void) {
        guard !busy else { return }
        busy = true
        Task {
            await work()
            busy = false
        }
    }
}
