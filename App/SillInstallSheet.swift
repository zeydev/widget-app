import DesignKit
import SharedStore
import SwiftUI
import TelemetryKit
import WidgetCore

struct SillInstallSheet: View {
    let design: WidgetDesign
    let size: WidgetSize
    let isNew: Bool
    var weather: WeatherData? = nil
    var health: HealthData? = nil
    var web: [String: JSONValue]? = nil
    var phone: PhoneValues = PhoneValues()
    var state: WidgetInteractionState? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var showingGuide: Bool

    init(design: WidgetDesign, size: WidgetSize, isNew: Bool, showsSaved: Bool, weather: WeatherData? = nil, health: HealthData? = nil, web: [String: JSONValue]? = nil, phone: PhoneValues = PhoneValues(), state: WidgetInteractionState? = nil) {
        self.design = design
        self.size = size
        self.isNew = isNew
        self.weather = weather
        self.health = health
        self.web = web
        self.phone = phone
        self.state = state
        _showingGuide = State(initialValue: !showsSaved)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                // The sheet can grow, but its one live thumbnail stays at
                // the same inset and scale while the instructions replace Saved.
                SillWidgetTile(
                    design: design, size: size, weather: weather, health: health,
                    web: web, phone: phone, state: state
                )
                .frame(maxWidth: thumbnailWidth)
                .contentShape(.accessibility, Rectangle())
                .accessibilityIdentifier("install-thumbnail")
                .overlay(alignment: .topTrailing) {
                    // Ride in with the sheet. Keep the tile's layout and hit area
                    // unchanged when Add removes the check.
                    if isNew && !showingGuide {
                        Image(systemName: "checkmark.circle.fill")
                            .resizable()
                            .foregroundStyle(theme.positive)
                            .frame(width: 36, height: 36)
                            .padding(3)
                            .background(theme.surface, in: Circle())
                            .padding(.top, -18)
                            .padding(.trailing, -16)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                if showingGuide {
                    SillInstallGuide(design: design, size: size, designStepTitle: "Choose \(design.name)")
                } else {
                    savedHeader
                        .accessibilitySortPriority(1)
                }
            }
            .frame(maxWidth: 480)
            .padding(.horizontal, 20)
            .padding(.top, 27)
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity)
        }
        .sillScreen(showingGuide ? .guide : .saved)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 10) {
                if showingGuide {
                    SillPrimaryButton(title: "Got it") {
                        Telemetry.capture(SillEvent.guideFinished)
                        dismiss()
                    }
                        .accessibilityIdentifier("finish-guide")
                } else {
                    SillPrimaryButton(title: "Add to Home Screen") {
                        showingGuide = true
                    }
                        .accessibilityIdentifier("add-to-home-screen")
                    Button("Done") { dismiss() }
                        .font(theme.body(size: 17).weight(.semibold))
                        .padding(.vertical, 15)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .foregroundStyle(theme.accent)
                        .background(theme.background, in: Capsule())
                        .buttonStyle(PressButtonStyle())
                        .accessibilityIdentifier("dismiss-saved")
                }
            }
            .frame(maxWidth: 480)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(theme.surface)
        }
        .presentationBackground(theme.surface)
        .presentationDragIndicator(.visible)
        .presentationDetents(detents)
    }

    private var detents: Set<PresentationDetent> {
        if textSize.isAccessibilitySize { return [.large] }
        if showingGuide {
            // Allow for a wrapped heading, all three illustrated steps and the pinned action.
            // Larger type can wrap several lines at once, so use the full sheet there.
            if textSize > .large { return [.large] }
            return [.height(thumbnailHeight + 590), .large]
        }
        // Keep space for a wrapped name and both actions at the fitted stop.
        let details: CGFloat = textSize >= .xxLarge ? 320 : 260
        return [.height(thumbnailHeight + details), .large]
    }

    private var savedHeader: some View {
        VStack(spacing: 7) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    savedStatus
                    Text("·").foregroundStyle(theme.textMuted).accessibilityHidden(true)
                    savedName
                }
                .fixedSize()
                VStack(spacing: 4) {
                    savedStatus
                    savedName
                }
            }
            Text(isNew
                 ? "Add it to your Home Screen now or later."
                 : "If it's on your Home Screen, it will update there too.")
                .font(theme.body(size: 15))
                .foregroundStyle(theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("saved-placement")
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    private var savedStatus: some View {
        HStack(spacing: 5) {
            if !isNew {
                InstallAccent(isCheck: true) { amount in
                    Image(systemName: "checkmark")
                        .font(theme.body(size: 15).weight(.bold))
                        .foregroundStyle(theme.positive)
                        .scaleEffect(1 - 0.1 * amount)
                        .opacity(1 - 0.5 * amount)
                }
                .accessibilityHidden(true)
            }
            Text(isNew ? "Saved" : "Changes saved")
                .font(theme.body(size: 17).weight(.semibold))
                .foregroundStyle(theme.text)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("widget-saved")
        }
    }

    private var savedName: some View {
        Text(verbatim: design.name)
            .font(theme.display(size: 18))
            .foregroundStyle(theme.text)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("saved-widget-name")
    }

    private var thumbnailHeight: CGFloat {
        size == .large || size == .extraLarge ? 190 : 132
    }

    private var thumbnailWidth: CGFloat {
        min(280, thumbnailHeight * CGFloat(size.referenceWidth / size.referenceHeight))
    }
}

/// Both illustrations resolve once, after presentation and when visible.
private struct InstallAccent<Content: View>: View {
    var isCheck = false
    @ViewBuilder let content: (Double) -> Content
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var presented = false
    @State private var visible = false
    @State private var started = false
    @State private var interrupted = false

    private var canAnimate: Bool { scenePhase == .active && !reduceMotion && !voiceOver }
    private var ready: Bool { presented && visible && canAnimate }

    var body: some View {
        Group {
            if interrupted || !canAnimate {
                content(0)
            } else if isCheck {
                content(started ? 0 : 1)
                    .animation(Motion.out(Motion.Duration.fast, reduceMotion: reduceMotion), value: started)
            } else {
                KeyframeAnimator(initialValue: 0.0, trigger: started) { amount in
                    content(amount)
                } keyframes: { _ in
                    CubicKeyframe(1.0, duration: Motion.Duration.press)
                    CubicKeyframe(-0.45, duration: Motion.Duration.standard / 2)
                    CubicKeyframe(0.0, duration: Motion.Duration.fast / 2)
                }
            }
        }
        .background {
            if !presented && !interrupted {
                SillPresentationObserver { presented = $0 }
            }
        }
        .onGeometryChange(for: Bool.self) { geometry in
            guard let viewport = geometry.bounds(of: .scrollView) else { return false }
            return viewport.contains(CGRect(origin: .zero, size: geometry.size))
        } action: { visible = $0 }
        .onChange(of: ready, initial: true) { _, ready in
            if ready && !interrupted { started = true }
            if !ready && started { interrupted = true }
        }
        .onChange(of: canAnimate, initial: true) { _, enabled in
            if !enabled { interrupted = true }
        }
        .onDisappear { interrupted = true }
    }
}

/// The three-step add-to-Home-Screen guide, shared by the saved sheet and
/// first-run onboarding. Illustrations use the bundled iOS app icons and
/// real jiggle motion, which Reduce Motion holds still.
struct SillInstallGuide: View {
    let design: WidgetDesign
    let size: WidgetSize
    var showsHeader: Bool = true
    var title: String = "Add it to your Home Screen"
    var subtitle: String = "Place your widget in three steps."
    var designStepTitle: String? = nil

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if showsHeader {
                VStack(spacing: 7) {
                    Text(title)
                        .font(theme.display(size: 28))
                        .accessibilityAddTraits(.isHeader)
                    Text(subtitle)
                        .font(theme.body(size: 15))
                        .foregroundStyle(theme.textMuted)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 9)
            }
            step(1, "Touch and hold the Home Screen", "Hold an empty spot until the apps jiggle.") {
                HStack(spacing: 7) {
                    InstallAccent { amount in
                        SillHomeIcons(rows: 1, iconWidth: 28, showsLabels: false, editModeOffset: 4 * amount)
                    }
                    .frame(width: 130)
                    Image(systemName: "hand.tap.fill")
                        .font(theme.display(size: 22))
                        .foregroundStyle(theme.accent)
                }
            }
            stepDivider
            step(2, "Tap Edit, then Add Widget", "On iOS 17, tap the plus button. Search for Sill and add the \(size.title.lowercased()) size.") {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) { guideChip("Edit"); guideChip("Add Widget"); guideChip("Sill") }
                    VStack(alignment: .leading, spacing: 6) { guideChip("Edit"); guideChip("Add Widget"); guideChip("Sill") }
                }
            }
            stepDivider
            step(3, designStepTitle ?? "Choose your design", "Touch and hold the new widget, tap Edit Widget, then choose \(design.name).") {
                ViewThatFits(in: .horizontal) {
                    HStack { Text("Design"); Spacer(minLength: 12); Text(design.name).foregroundStyle(theme.accent) }
                    VStack(alignment: .leading, spacing: 5) { Text("Design"); Text(design.name).foregroundStyle(theme.accent) }
                }
                .font(theme.body(size: 15).weight(.medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(theme.text.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .foregroundStyle(theme.text)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Starts under the step text: 28 for the number, 12 for the gap.
    private var stepDivider: some View {
        Rectangle()
            .fill(theme.rule)
            .frame(height: 1)
            .padding(.leading, 40)
            .accessibilityHidden(true)
    }

    private func step<Illustration: View>(
        _ number: Int, _ title: String, _ detail: String, @ViewBuilder illustration: () -> Illustration
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number.formatted())
                .font(theme.body(size: 15).weight(.bold).monospacedDigit())
                .foregroundStyle(theme.accent)
                .frame(minWidth: 28, minHeight: 28)
                .background(theme.accent.opacity(0.10), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(theme.body(size: 16).weight(.semibold))
                Text(detail).font(theme.body(size: 15)).foregroundStyle(theme.textMuted)
                illustration()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 5)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func guideChip(_ label: String) -> some View {
        Text(label)
            .font(theme.body(size: 13).weight(.medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(theme.text.opacity(0.07), in: Capsule())
    }
}
