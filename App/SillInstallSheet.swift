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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var showingGuide: Bool
    @State private var enteringGuide = false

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
        // Measure before the action inset, which changes when Add is tapped.
        GeometryReader { sheet in
            content(centered: isNew && textSize <= .large
                    && sheet.size.width >= 390 && sheet.size.height >= 720)
        }
        .onChange(of: showingGuide) { _, _ in
            // Add has already swapped the receipt and actions. Only the copy settles.
            guard enteringGuide else { return }
            let arrival = reduceMotion
                ? Motion.out(Motion.Duration.fast, reduceMotion: voiceOver)
                : Motion.spring(.screenArrival, reduceMotion: voiceOver)
            withAnimation(arrival) { enteringGuide = false }
        }
        .presentationBackground(theme.surface)
        .presentationDragIndicator(.visible)
        .presentationDetents([.large])
    }

    private func content(centered: Bool) -> some View {
        let guide = SillInstallGuide(design: design, size: size, showsHeader: !centered,
                                     designStepTitle: "Choose \(design.name)")
        let lift: CGFloat = enteringGuide && !reduceMotion && !voiceOver ? 18 : 0
        let opacity = enteringGuide && !voiceOver ? 0.25 : 1.0
        return GeometryReader { viewport in
            ScrollView {
                VStack(spacing: 18) {
                    if centered {
                        // Reserve the actual heading height, including a wrapped line.
                        // Add fills that space without moving the live tile.
                        guide.heading(in: theme)
                            .fixedSize(horizontal: false, vertical: true)
                            .offset(y: lift)
                            .opacity(showingGuide ? opacity : 0)
                            .accessibilityHidden(!showingGuide)
                            .allowsHitTesting(showingGuide)
                    }
                    SillWidgetTile(
                        design: design, size: size, weather: weather, health: health,
                        web: web, phone: phone, state: state
                    )
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: thumbnailWidth)
                    .contentShape(.accessibility, Rectangle())
                    .accessibilityIdentifier("install-thumbnail")
                    .background {
                        if isNew, !showingGuide {
                            // Only the art has to fit. A long name can scroll below it.
                            InstallAccent(receipt: true) { amount in
                                let close = Motion.out(Motion.Duration.fast, reduceMotion: reduceMotion)
                                ZStack {
                                    SavePane(turn: -amount, referenceWidth: size.referenceWidth, sheetWidth: viewport.size.width)
                                        .animation(close, value: amount)
                                    SavePane(turn: amount, referenceWidth: size.referenceWidth, sheetWidth: viewport.size.width)
                                        .animation(close?.delay(0.05), value: amount)
                                }
                            }
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                        }
                    }
                    if showingGuide {
                        guide
                            .fixedSize(horizontal: false, vertical: true)
                            .offset(y: lift)
                            .opacity(opacity)
                    } else {
                        savedHeader(centered: centered)
                            .padding(.top, centered ? 16 : 0)
                            .frame(maxHeight: .infinity)
                            .accessibilitySortPriority(1)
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
                        enteringGuide = !voiceOver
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
            .padding(.bottom, centered && !showingGuide ? 80 : 0)
            .frame(maxWidth: .infinity)
            .background(theme.surface)
        }
    }

    private func savedHeader(centered: Bool) -> some View {
        VStack(spacing: 7) {
            savedStatus(centered: centered)
                .fixedSize(horizontal: false, vertical: true)
            savedName
                .font(theme.display(size: centered ? 22 : 18))
            if isNew { Spacer(minLength: 0) }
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

    private func savedStatus(centered: Bool) -> some View {
        let size: CGFloat = centered ? 34 : 26
        return HStack(spacing: 8) {
            Image(systemName: isNew ? "checkmark.circle.fill" : "checkmark")
                .font(theme.body(size: isNew ? size : 17).weight(.bold))
                .foregroundStyle(theme.positive)
                .accessibilityHidden(true)
            Text(isNew ? "Saved" : "Changes saved")
                .font(theme.display(size: isNew ? size : 22))
                .foregroundStyle(theme.text)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("widget-saved")
        }
    }

    private var savedName: some View {
        Text(verbatim: design.name)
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

/// A signed turn opens a back to the left (opal) or right (cobalt).
/// The front is the live widget and never participates in this transform.
private struct SavePane: View, Animatable {
    var turn: Double
    let referenceWidth: Double
    let sheetWidth: CGFloat

    var animatableData: Double {
        get { turn }
        set { turn = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let canvas = CGRect(origin: .zero, size: size)
            let tile = canvas.insetBy(dx: 24, dy: 24)
            guard turn != 0, tile.width > 0, tile.height > 20 else { return }
            let radius = 22 * tile.width / CGFloat(referenceWidth)
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            var outside = Path(canvas)
            outside.addPath(shape.path(in: tile.insetBy(dx: -1, dy: -1)))
            context.clip(to: outside, style: FillStyle(eoFill: true))

            // Pivot near the lower edge. Project the outer corner out and up,
            // keeping the inner corner behind the tile and clear of the grabber.
            let reach = min(24, max(0, (sheetWidth - tile.width) / 2 - 10)) * CGFloat(turn)
            let lift = 20 * CGFloat(turn)
            let face = CGRect(x: -tile.width / 2, y: -tile.height, width: tile.width, height: tile.height - 20)
            context.translateBy(x: tile.midX, y: tile.maxY)
            context.concatenate(CGAffineTransform(a: 1, b: -2 * lift / tile.width,
                                                  c: -reach / tile.height, d: 1, tx: 0, ty: 0))
            let colors = turn < 0
                ? [Color(hex: 0x70E7E4), Color(hex: 0xD6EDFF), Color(hex: 0x88B1FF)]
                : [Color(hex: 0x4789FF), Color(hex: 0x002AF4), Color(hex: 0x2E62FE)]
            context.fill(shape.path(in: face), with: .linearGradient(Gradient(colors: colors),
                startPoint: CGPoint(x: face.minX, y: face.minY), endPoint: CGPoint(x: face.maxX, y: face.maxY)))
        }
        .padding(-24)
    }
}

/// Both illustrations resolve once, after presentation and when visible.
private struct InstallAccent<Content: View>: View {
    var receipt = false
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
        scenePhase == .active && !reduceMotion && !voiceOver && !(receipt && reduceTransparency)
    }
    private var ready: Bool { !receipt && presented && visible && canAnimate }

    var body: some View {
        Group {
            if receipt {
                Color.clear.background {
                    if visible && canAnimate && !interrupted {
                        content(presented ? 0 : 1)
                    }
                }
            } else {
                KeyframeAnimator(initialValue: 0.0, trigger: started) { amount in
                    content(interrupted || !canAnimate ? 0 : amount)
                } keyframes: { _ in
                    CubicKeyframe(1.0, duration: Motion.Duration.press)
                    CubicKeyframe(-0.45, duration: Motion.Duration.standard / 2)
                    CubicKeyframe(0.0, duration: Motion.Duration.fast / 2)
                }
            }
        }
        .background {
            if canAnimate && !presented && !interrupted {
                SillPresentationObserver { arrived in
                    if receipt && (!arrived || !visible) { interrupted = true }
                    presented = arrived
                }
                .task {
                    // Discard the decoration if UIKit never reports arrival.
                    // A normal callback removes the observer and cancels this task.
                    guard receipt else { return }
                    do { try await Task.sleep(for: .seconds(1)) } catch { return }
                    if !presented { interrupted = true }
                }
            }
        }
        .onGeometryChange(for: Bool.self) { geometry in
            guard let viewport = geometry.bounds(of: .scrollView) else { return false }
            return viewport.contains(CGRect(origin: .zero, size: geometry.size))
        } action: { nowVisible in
            if receipt && visible && !nowVisible { interrupted = true }
            visible = nowVisible
        }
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

    fileprivate func heading(in theme: any Theme) -> some View {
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
        .foregroundStyle(theme.text)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if showsHeader {
                heading(in: theme)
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
