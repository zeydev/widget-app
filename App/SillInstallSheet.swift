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
        // Let the caption share the free space below the artwork. Only
        // the content below it changes when the guide takes over.
        GeometryReader { viewport in
            ScrollView {
                let art = SillWidgetTile(
                    design: design, size: size, weather: weather, health: health,
                    web: web, phone: phone, state: state
                )
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: thumbnailWidth)
                .contentShape(.accessibility, Rectangle())
                .accessibilityIdentifier("install-thumbnail")
                // One pulse for the glass and the check. Keep the live
                // renderer outside the per-frame work, even on interruption.
                InstallAccent(receipt: true, enabled: !showingGuide) { amount in
                    VStack(spacing: 18) {
                        art.background {
                            if isNew, amount > 0 {
                                SavePanes(amount: min(1, amount), referenceWidth: size.referenceWidth)
                            }
                        }
                        if showingGuide {
                            SillInstallGuide(design: design, size: size, designStepTitle: "Choose \(design.name)")
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            savedHeader(amount: amount)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxHeight: .infinity)
                                .accessibilitySortPriority(1)
                        }
                    }
                }
                .frame(maxWidth: 480)
                .padding(.horizontal, 16)
                .padding(.top, 27)
                .padding(.bottom, 14)
                .frame(maxWidth: .infinity, minHeight: viewport.size.height, alignment: .top)
            }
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
        .presentationDetents([.large])
    }

    private func savedHeader(amount: Double) -> some View {
        VStack(spacing: 7) {
            savedStatus(amount: amount)
            savedName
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

    private func savedStatus(amount: Double) -> some View {
        // The check takes the rebound as the two panes tuck away.
        let scale = isNew ? 1 - 0.08 * max(0, amount) - 0.4 * min(0, amount) : 1 + 0.08 * amount
        return HStack(spacing: 8) {
            Image(systemName: isNew ? "checkmark.circle.fill" : "checkmark")
                .font(theme.body(size: isNew ? 26 : 17).weight(.bold))
                .foregroundStyle(theme.positive)
                .scaleEffect(scale)
                .accessibilityHidden(true)
            Text(isNew ? "Saved" : "Changes saved")
                .font(theme.display(size: isNew ? 26 : 22))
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

    private var thumbnailWidth: CGFloat {
        // Allow a wrapped guide title above three steps and the pinned action.
        let height: CGFloat = size == .large || size == .extraLarge ? 176 : 164
        return min(350, height * CGFloat(size.referenceWidth / size.referenceHeight))
    }
}

/// The glass is clipped to the outside of the tile, including when
/// the design itself is clear. Only the two exposed edges are drawn.
private struct SavePanes: View {
    let amount: Double
    let referenceWidth: Double

    var body: some View {
        Canvas { context, size in
            let canvas = CGRect(origin: .zero, size: size)
            let tile = canvas.insetBy(dx: 24, dy: 24)
            guard tile.width > 0, tile.height > 0 else { return }
            let radius = 22 * tile.width / CGFloat(referenceWidth)
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            var outside = Path(canvas)
            outside.addPath(shape.path(in: tile.insetBy(dx: -1, dy: -1)))
            context.clip(to: outside, style: FillStyle(eoFill: true))

            // Use the Welcome glass colors. Cap the lift at the wide
            // corners of Medium so both panes clear the caption.
            let angle = min(11, 1900 / Double(tile.width)) * amount
            let face = shape.path(in: tile.offsetBy(dx: -tile.midX, dy: -tile.midY))
            context.translateBy(x: tile.midX, y: tile.midY)
            func pane(_ degrees: Double, _ colors: [Color]) {
                var layer = context
                layer.rotate(by: .degrees(degrees))
                layer.fill(face, with: .linearGradient(Gradient(colors: colors),
                    startPoint: CGPoint(x: -tile.width / 2, y: -tile.height / 2),
                    endPoint: CGPoint(x: tile.width / 2, y: tile.height / 2)))
            }
            pane(angle, [Color(hex: 0x70E7E4), Color(hex: 0xD6EDFF), Color(hex: 0x88B1FF)])
            pane(-angle, [Color(hex: 0x4789FF), Color(hex: 0x002AF4), Color(hex: 0x2E62FE)])
        }
        .padding(-24)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Both illustrations resolve once, after presentation and when visible.
private struct InstallAccent<Content: View>: View {
    var receipt = false
    var enabled = true
    @ViewBuilder let content: (Double) -> Content
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var presented = false
    @State private var visible = false
    @State private var started = false
    @State private var interrupted = false

    private var canAnimate: Bool {
        enabled && scenePhase == .active && !reduceMotion && !voiceOver && !(receipt && reduceTransparency)
    }
    private var ready: Bool { presented && visible && canAnimate }

    var body: some View {
        KeyframeAnimator(initialValue: 0.0, trigger: started) { amount in
            content(interrupted || !canAnimate ? 0 : amount)
        } keyframes: { _ in
            CubicKeyframe(1.0, duration: Motion.Duration.press)
            CubicKeyframe(-0.45, duration: Motion.Duration.standard / 2)
            CubicKeyframe(0.0, duration: Motion.Duration.fast / 2)
        }
        .background {
            if canAnimate && !presented && !interrupted {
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
