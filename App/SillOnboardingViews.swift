import BillingKit
import DesignKit
import Foundation
import SharedStore
import SwiftUI
import TelemetryKit
import UIKit
import WidgetCore

// MARK: - Welcome

struct SillOnboardingWelcomeView: View {
    @Binding var settled: Bool
    let onContinue: () -> Void
    /// For someone who already has a plan, for example after a reinstall.
    /// Returns what to say when nothing was found.
    let onRestore: () async -> String?
    /// Test builds only: a long press on the headline opens Settings, where
    /// the bridge address lives.
    var onDeveloper: (() -> Void)? = nil

    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var restoring = false
    @State private var note: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var scenePhase
    @State private var start = ContinuousClock().now
    @State private var showStart = false
    @State private var showRestore = false
    @State private var hasReplayed = false

    private var still: Bool { reduceMotion || voiceOver || textSize > .large }
    private var ready: Bool { still || settled }
    private var actionsReady: Bool { ready || hasReplayed }

    var body: some View {
        Group {
            if textSize > .large {
                ScrollView {
                    VStack(spacing: 10) {
                        showcase.frame(height: 310)
                        Text("Every widget starts as a sentence.")
                            .font(theme.display(size: 38))
                            .accessibilityAddTraits(.isHeader)
                            .onLongPressGesture(minimumDuration: 2) { onDeveloper?() }
                        restoreNote
                    }
                    .padding(.horizontal, 20)
                    .multilineTextAlignment(.center)
                }
            } else {
                VStack(spacing: 8) {
                    showcase
                    restoreNote
                }
                .ignoresSafeArea(edges: .top)
            }
        }
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
        .safeAreaInset(edge: .bottom, spacing: 0) { actions }
        .background(theme.background.ignoresSafeArea())
        .task(id: ready ? nil : start) {
            guard !ready else { return }
            #if DEBUG
            if SillShowcaseColumns.heldTime(replay: hasReplayed) != nil { return }
            #endif
            let clock = ContinuousClock()
            let flight = start.advanced(by: .seconds(SillOnboardingFlick.hold))
            do {
                try await clock.sleep(until: flight.advanced(by: .seconds(SillOnboardingFlick.actions)))
                showStart = true
                try await clock.sleep(until: flight.advanced(by: .seconds(SillOnboardingFlick.restore)))
                showRestore = true
                try await clock.sleep(until: flight.advanced(by: .seconds(SillOnboardingFlick.end)))
                settled = true
            } catch { return }
        }
        .onChange(of: still, initial: true) { _, active in
            if active { settled = true }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { settled = true }
        }
        .onDisappear { settled = true }
    }

    private var showcase: some View {
        SillShowcaseColumns(start: start, still: ready, includeTitle: textSize <= .large, replay: hasReplayed)
            .overlay {
                if !still {
                    Button(action: toggleMotion) {
                        Color.clear.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(restoring)
                    .accessibilityLabel(showRestore || settled ? "Replay the glass animation" : "Skip animation")
                    .accessibilityIdentifier("first-run-animation")
                    #if DEBUG
                    // A completed replay and the initial resting pose have the same label.
                    .accessibilityValue(SillUITestOptions().forceOnboarding && hasReplayed && settled
                                        ? "Replay finished" : "")
                    #endif
                    .padding(.bottom, 90)
                }
            }
            .overlay(alignment: .bottom) {
                if textSize <= .large {
                    Color.clear.frame(height: 90)
                        .contentShape(Rectangle())
                        .onLongPressGesture(minimumDuration: 2) { onDeveloper?() }
                        .accessibilityElement()
                        .accessibilityLabel("Every widget starts as a sentence.")
                        .accessibilityAddTraits(.isHeader)
                }
            }
    }

    private func toggleMotion() {
        if settled || showRestore {
            // Replay the artwork only. A skip or Back may have bypassed both reveals.
            hasReplayed = true
            start = .now
            settled = false
            showStart = false
            showRestore = false
        } else {
            settled = true
        }
    }

    private var restoreNote: some View {
        VStack(spacing: 0) {
            if let note {
                Text(note)
                    .font(theme.body(size: 13))
                    .foregroundStyle(theme.warning)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 16)
        .padding(.bottom, 48)
    }

    private var actions: some View {
        VStack(spacing: 0) {
            SillPrimaryButton(title: "Get started", action: onContinue)
                .accessibilityIdentifier("first-run-get-started")
                .modifier(WelcomeReveal(visible: actionsReady || showStart, immediate: actionsReady, height: 52))
            Button {
                Task {
                    restoring = true
                    note = await onRestore()
                    restoring = false
                }
            } label: {
                Text(restoring ? "Restoring..." : "Restore purchases")
                    .font(theme.body(size: 14))
                    .foregroundStyle(theme.textMuted)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("first-run-restore")
            .modifier(WelcomeReveal(visible: actionsReady || showRestore, immediate: actionsReady, height: 44))
        }
        .disabled(restoring)
        .padding(.horizontal, 20)
    }
}

private struct WelcomeReveal: ViewModifier {
    let visible: Bool
    let immediate: Bool
    let height: CGFloat

    func body(content: Content) -> some View {
        ZStack {
            if visible {
                content.transition(AnyTransition.opacity.combined(with: .offset(x: 0, y: 14)))
            } else {
                // Reserve the standard row without mounting a button in the accessibility tree.
                // Larger text uses the visible branch immediately and sizes to its content.
                Color.clear.frame(height: height).allowsHitTesting(false)
            }
        }
        .animation(Motion.out(0.26, reduceMotion: immediate || !visible), value: visible)
    }
}

// MARK: - Sentence

struct SillOnboardingSentenceView: View {
    @Binding var exampleShown: Bool
    let onBack: () -> Void
    let onSkip: () -> Void
    let onContinue: () -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            SillOnboardingTopBar(progress: 0.5, onBack: onBack, onSkip: onSkip)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Say it. Sill builds it.")
                        .font(theme.display(size: 28))
                        .foregroundStyle(theme.text)
                        .accessibilityAddTraits(.isHeader)
                    Text("Describe a widget in your own words.")
                        .font(theme.body(size: 17))
                        .foregroundStyle(theme.textMuted)
                        .padding(.top, 6)

                    SillShowcaseDemo(shown: $exampleShown)
                        .padding(.top, 40)

                    Text("Want it different? Say that too, and Sill changes it.")
                        .font(theme.body(size: 17))
                        .foregroundStyle(theme.textMuted)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 240)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 94)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            SillPrimaryButton(title: "Build my first widget", action: onContinue)
                .accessibilityIdentifier("first-run-build-first")
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
        }
        .background(SillTheme().grouped.ignoresSafeArea())
    }
}

// MARK: - Size picker

struct SillOnboardingSizeView: View {
    @Binding var selection: WidgetSizeChoice
    let onBack: () -> Void
    let onSkip: () -> Void
    let onContinue: () -> Void

    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let choices: [WidgetSizeChoice] = [.small, .medium, .large]

    private var columns: [GridItem] {
        let count = textSize.isAccessibilitySize ? 1 : 3
        return Array(repeating: GridItem(.flexible(), spacing: 13), count: count)
    }

    var body: some View {
        VStack(spacing: 0) {
            SillOnboardingTopBar(progress: nil, onBack: onBack, onSkip: onSkip)
            // The cards sit in the middle of the space left, and scroll when
            // the phone or the text size leaves none.
            ViewThatFits(in: .vertical) {
                VStack(alignment: .leading, spacing: 0) {
                    question
                    Spacer(minLength: 24)
                    cards
                    Spacer(minLength: 24)
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 36) {
                        question
                        cards
                    }
                    .padding(.bottom, 24)
                }
            }
            .padding(.horizontal, 20)
            SillPrimaryButton(title: "Continue", action: onContinue)
                .accessibilityIdentifier("first-run-size-continue")
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
        }
        .background(theme.background.ignoresSafeArea())
    }

    private var question: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Let's build your first widget")
                .font(theme.display(size: 28))
                .foregroundStyle(theme.text)
                .accessibilityAddTraits(.isHeader)
            Text("What size should this one be?")
                .font(theme.body(size: 16))
                .foregroundStyle(theme.textMuted)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var cards: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(choices) { choice in
                sizeCard(choice)
            }
        }
    }

    private func sizeCard(_ choice: WidgetSizeChoice) -> some View {
        let selected = selection == choice
        return Button {
            guard !selected else { return }
            selection = choice
            HapticEngine.shared.play(.tap)
        } label: {
            VStack(spacing: 12) {
                ZStack(alignment: .topTrailing) {
                    SillOnboardingSizeDiagram(choice: choice, selected: selected)
                        .padding(.horizontal, 10)
                        .padding(.top, 20)
                        .padding(.bottom, 12)
                        .frame(height: 226)
                        .frame(maxWidth: .infinity)
                        .background(
                            theme.surface,
                            in: RoundedRectangle(cornerRadius: 28, style: .continuous)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: 28, style: .continuous)
                                .strokeBorder(
                                    selected ? theme.accent : Color.clear,
                                    lineWidth: 2
                                )
                        }
                    if selected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 26, height: 26)
                            .background(theme.accent, in: Circle())
                            .offset(x: 8, y: -8)
                            .accessibilityHidden(true)
                    }
                }
                .frame(maxWidth: textSize.isAccessibilitySize ? 140 : .infinity)
                .animation(Motion.out(Motion.Duration.fast, reduceMotion: reduceMotion), value: selected)

                Text(choice.title)
                    .font(theme.body(size: 17).weight(selected ? .semibold : .regular))
                    .foregroundStyle(theme.text)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressButtonStyle())
        .accessibilityIdentifier("first-run-size-\(choice.rawValue)")
        .accessibilityLabel("\(choice.title) widget size")
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

private struct SillOnboardingSizeDiagram: View {
    let choice: WidgetSizeChoice
    let selected: Bool

    @Environment(\.theme) private var theme

    private let columns = 4
    private let rows = 8

    /// Home Screen cells the widget covers, as on an iPhone.
    private var span: (columns: Int, rows: Int) {
        switch choice {
        case .small: (2, 2)
        case .medium, .all: (4, 2)
        case .large: (4, 4)
        case .extraLarge: (4, 6)
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let gap: CGFloat = 4
            let cell = max(1, (proxy.size.width - gap * CGFloat(columns - 1)) / CGFloat(columns))
            let height = max(1, min(cell, (proxy.size.height - gap * CGFloat(rows - 1)) / CGFloat(rows)))
            let rowGap = max(gap, (proxy.size.height - height * CGFloat(rows)) / CGFloat(rows - 1))
            ZStack(alignment: .topLeading) {
                VStack(spacing: rowGap) {
                    ForEach(0..<rows, id: \.self) { _ in
                        HStack(spacing: gap) {
                            ForEach(0..<columns, id: \.self) { _ in
                                RoundedRectangle(cornerRadius: height * 0.28, style: .continuous)
                                    .fill(SillTheme().chatFill)
                                    .frame(width: cell, height: height)
                            }
                        }
                    }
                }
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selected ? theme.accent : theme.textMuted)
                    // The cells under it must not shine through.
                    .background(theme.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .frame(
                        width: cell * CGFloat(span.columns) + gap * CGFloat(span.columns - 1),
                        height: height * CGFloat(span.rows) + rowGap * CGFloat(span.rows - 1)
                    )
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - First prompt

struct SillOnboardingPromptView: View {
    @Binding var prompt: String
    @Binding var selection: WidgetSizeChoice
    let privacyURL: URL?
    let offersTrial: Bool
    let onBack: () -> Void
    let onSizeGuide: () -> Void
    let onSend: () -> Void

    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @FocusState private var focused: Bool

    private var canSend: Bool {
        !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            SillOnboardingTopBar(progress: 1, onBack: onBack, onSkip: nil)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("What would you like on your Home Screen?")
                            .font(theme.display(size: 35))
                            .tracking(-1.15)
                            .foregroundStyle(theme.text)
                            .accessibilityAddTraits(.isHeader)
                        composer.id("first-prompt-composer").padding(.top, 23)
                        ScrollView(.horizontal) {
                            HStack(alignment: .top, spacing: 0) {
                                suggestionPage { suggestions }
                                suggestionPage {
                                    chip("Air quality", symbol: "wind", index: 2, text: "Air quality before a run")
                                    chip("My next class", symbol: "book", index: 3, text: "My next class")
                                }
                            }
                        }
                        .scrollTargetBehavior(.paging)
                        .scrollIndicators(.hidden)
                        .padding(.top, 16)
                        legalNote.padding(.top, 20)
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: canSend) {
                    // Keyboard avoidance keeps the caret visible but can cover Send.
                    // Reveal only the obscured part, once the prompt is actionable.
                    guard canSend, textSize.isAccessibilitySize else { return }
                    withAnimation(Motion.out(Motion.Duration.standard, reduceMotion: reduceMotion || voiceOver)) {
                        proxy.scrollTo("first-prompt-composer")
                    }
                }
            }
        }
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .background(theme.background.ignoresSafeArea())
        .onAppear { focused = true }
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("Describe a widget...", text: $prompt, axis: .vertical)
                .focused($focused)
                .font(theme.body(size: 20))
                .foregroundStyle(theme.text)
                .lineLimit(2...6)
                .textInputAutocapitalization(.sentences)
                .padding(.horizontal, 5)
                .accessibilityLabel("Describe your first widget")
                .accessibilityHint("For example, a countdown to a trip")
                .accessibilityIdentifier("first-run-prompt-field")
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                sizeMenu
                Spacer(minLength: 0)
                Button(action: send) {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 19, weight: .medium))
                        .foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .background(SillTheme().actionFill, in: Circle())
                        .opacity(canSend ? 1 : 0.4)
                        .frame(width: 44, height: 44)
                        .contentShape(Circle())
                }
                .buttonStyle(PressButtonStyle())
                .disabled(!canSend)
                .accessibilityLabel("Build my widget")
                .accessibilityIdentifier("first-run-prompt-send")
            }
        }
        .padding(12)
        .padding(.top, 4)
        .frame(minHeight: 164)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 28))
        .overlay {
            RoundedRectangle(cornerRadius: 28)
                .strokeBorder(focused ? theme.accent : theme.rule, lineWidth: focused ? 1.5 : 1)
                .allowsHitTesting(false)
        }
        .shadow(color: theme.accent.opacity(focused ? 0.08 : 0), radius: 6, y: 3)
    }

    private var sizeMenu: some View {
        Menu {
            ForEach([WidgetSizeChoice.small, .medium, .large]) { choice in
                Button {
                    selection = choice
                    focused = true
                } label: {
                    if choice == selection {
                        Label(choice.title, systemImage: "checkmark")
                    } else {
                        Text(choice.title)
                    }
                }
                .accessibilityIdentifier("first-run-size-\(choice.rawValue)")
            }
            Divider()
            Button("Size guide", action: onSizeGuide)
                .accessibilityIdentifier("first-run-size-guide")
        } label: {
            HStack(spacing: 6) {
                Image(systemName: selection == .medium ? "rectangle" : "square")
                    .font(.system(size: selection == .small ? 11 : 15))
                Text(selection.title)
                Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold))
            }
            .font(theme.body(size: 15).weight(.medium))
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .foregroundStyle(SillTheme().pearlLabel)
            .background(SillTheme().pearlSelection, in: Capsule())
        }
        .accessibilityLabel("Widget size")
        .accessibilityValue(selection.title)
        .accessibilityIdentifier("first-run-change-size")
    }

    private func suggestionPage<Chips: View>(@ViewBuilder chips: () -> Chips) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { chips() }
            VStack(alignment: .leading, spacing: 8) { chips() }
        }
        .containerRelativeFrame(.horizontal, alignment: .leading)
    }

    @ViewBuilder private var suggestions: some View {
        chip("Kyoto countdown", symbol: "sun.max", index: 0,
             text: "Count down the days until my trip to Kyoto on January 4.")
        chip("The moon tonight", symbol: "moon", index: 1,
             text: "Show tonight's moon phase and when the moon rises.")
    }

    private func chip(_ label: String, symbol: String, index: Int, text: String) -> some View {
        Button {
            prompt = text
            focused = true
        } label: {
            HStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 14))
                Text(label).font(theme.body(size: 15).weight(.medium))
            }
            .foregroundStyle(theme.text)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .overlay(Capsule().strokeBorder(theme.rule))
            .contentShape(Capsule())
        }
        .buttonStyle(PressButtonStyle())
        .accessibilityHint("Fills the prompt. You can edit it before sending.")
        .accessibilityIdentifier("first-run-suggestion-\(index)")
    }

    private var legalCopy: AttributedString {
        var text = AttributedString(
            "Free to make. Using it needs a \(offersTrial ? "free trial" : "plan"). By sending, you agree that an AI provider gets what you type."
        )
        if let privacyURL {
            text += AttributedString(" ")
            var link = AttributedString("Privacy")
            link.link = privacyURL
            link.swiftUI.underlineStyle = .single
            text += link
        }
        return text
    }

    private var legalNote: some View {
        Text(legalCopy)
            .font(theme.body(size: 13))
            .foregroundStyle(theme.textMuted)
            .tint(SillTheme().pearlLabel)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func send() {
        guard canSend else { return }
        focused = false
        onSend()
    }
}

// MARK: - Home Screen preview

struct SillOnboardingPreviewView: View {
    let design: WidgetDesign
    @Binding var size: WidgetSize
    let weather: WeatherData?
    let health: HealthData?
    let web: [String: JSONValue]?
    let phone: PhoneValues
    let state: WidgetInteractionState?
    let onBack: () -> Void
    let onRequestSize: ((WidgetSize) -> Void)?
    let onPutOnHomeScreen: () -> Void

    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var appearance: ColorScheme?

    var body: some View {
        VStack(spacing: 0) {
            header
            GeometryReader { proxy in
                ScrollView {
                    VStack(spacing: 20) {
                        homeScreen(width: min(340, proxy.size.width * 0.74, max(195, (proxy.size.height - 140) * 0.489)))
                        SillPreviewSizePicker(design: design, size: $size, onRequestSize: onRequestSize)
                            .padding(.horizontal, 12)
                        appearancePicker
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
                .defaultScrollAnchor(.top)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SillPrimaryButton(title: "Put it on my Home Screen", action: onPutOnHomeScreen)
                .accessibilityIdentifier("first-run-put-on-home-screen")
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .background(SillTheme().previewGround)
        }
        .background(SillTheme().previewGround.ignoresSafeArea())
    }

    private var appearancePicker: some View {
        Picker("Preview appearance", selection: Binding(
            get: { appearance ?? colorScheme },
            set: { value in
                withAnimation(Motion.out(0.26, reduceMotion: reduceMotion)) {
                    appearance = value
                }
            }
        )) {
            Text("Light").tag(ColorScheme.light)
            Text("Dark").tag(ColorScheme.dark)
        }
        .pickerStyle(.segmented)
        .frame(maxWidth: textSize.isAccessibilitySize ? .infinity : 168)
        .padding(.horizontal, 20)
        .accessibilityIdentifier("toggle-preview-appearance")
    }

    private func homeScreen(width: CGFloat) -> some View {
        SillHomeScreenMock(
            design: design, size: size, isDark: (appearance ?? colorScheme) == .dark,
            weather: weather, health: health, web: web, phone: phone, state: state
        )
        .frame(width: width)
        .shadow(color: .black.opacity(0.16), radius: 9, y: 7)
        .accessibilityIdentifier("first-run-preview-home")
        .accessibilityValue(size.title)
    }

    private var header: some View {
        HStack(spacing: 12) {
            SillRoundButton(symbol: "chevron.left", label: "Back", action: onBack)
                .accessibilityIdentifier("first-run-preview-back")
            Spacer(minLength: 0)
            VStack(spacing: 1) {
                Text(design.name)
                    .font(theme.body(size: 17).weight(.semibold))
                    .foregroundStyle(theme.text)
                    .lineLimit(1)
                Text("Home Screen preview")
                    .font(theme.body(size: 12))
                    .foregroundStyle(theme.textMuted)
            }
            .multilineTextAlignment(.center)
            Spacer(minLength: 0)
            Color.clear
                .frame(width: 44, height: 44)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }
}

// MARK: - Placement

struct SillOnboardingPlacementView: View {
    let design: WidgetDesign
    let size: WidgetSize
    let name: String
    let live: SillLiveValues
    let trialEnd: Date?
    let onPlaced: () -> Void

    @Environment(\.theme) private var theme
    @State private var showingInstallHelp = false

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                live.tile(design, size)
                    .frame(maxWidth: size == .medium ? 279 : 220)
                    .padding(.top, 8)
                    .accessibilityIdentifier("first-run-placement-widget")

                Text(headline)
                    .font(theme.display(size: 31))
                    .tracking(-1)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("first-run-placement-title")

                Text(subtitle)
                    .font(theme.body(size: 16))
                    .foregroundStyle(theme.textMuted)
                    .multilineTextAlignment(.center)

                SillInstallGuide(
                    design: design,
                    size: size,
                    showsHeader: false,
                    designStepTitle: "Choose \(design.name)"
                )
                .padding(.top, 12)

                Button("Sill isn't in the list") {
                    showingInstallHelp = true
                }
                .font(theme.body(size: 16).weight(.medium))
                .foregroundStyle(theme.accent)
                .frame(minHeight: 44)
                .padding(.top, 4)
                .accessibilityIdentifier("first-run-install-missing")
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 10) {
                Text("Come back here when it is placed.")
                    .font(theme.body(size: 13))
                    .foregroundStyle(theme.textMuted)
                SillPrimaryButton(title: "I placed it", action: onPlaced)
                    .accessibilityIdentifier("first-run-placed")
            }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .background(theme.background)
        }
        .background(theme.background.ignoresSafeArea())
        .alert("Sill isn't in the list?", isPresented: $showingInstallHelp) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Open Sill once, then hold your Home Screen and tap Add Widget again. If Sill still isn't listed, restart your iPhone and look again.")
        }
    }

    private var headline: String {
        if trialEnd != nil {
            return "Your trial is on.\nNow place \(name)."
        }
        return "Your widget is ready.\nNow place \(name)."
    }

    private var subtitle: String {
        if let trialEnd {
            let end = trialEnd.formatted(.dateTime.month(.wide).day())
            return "Add your widget from the Home Screen. Free until \(end)."
        }
        return "Add your widget from the Home Screen."
    }
}

// MARK: - Trial reminder

struct SillOnboardingReminderView: View {
    let design: WidgetDesign
    let size: WidgetSize
    let name: String
    let live: SillLiveValues
    /// Nil while the plan is being checked, and once the trial was cancelled or
    /// ended. This screen can stay open across both.
    let offer: SillPlanCenter.ReminderOffer?
    let isVerified: Bool
    /// The Developer simulation asks for nothing and schedules nothing.
    var isSimulated = false
    let onDone: () -> Void

    @Environment(\.theme) private var theme
    @Environment(SillPlanCenter.self) private var plan: SillPlanCenter?
    @State private var busy = false
    @State private var note: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Text("\(name) is on your Home Screen.")
                    .font(theme.display(size: 40))
                    .tracking(-1.4)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("first-run-reminder-title")
                    .padding(.top, 60)

                live.tile(design, size)
                    .padding(.top, 40)

                VStack(spacing: 10) {
                    Text(offersNothing ? "There is no trial reminder to set" : "Want a reminder before your trial ends?")
                        .font(theme.body(size: 20).weight(.semibold))
                        .foregroundStyle(theme.text)
                        .multilineTextAlignment(.center)

                    Text(detail)
                        .font(theme.body(size: 17))
                        .foregroundStyle(theme.textMuted)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: 245)
                .padding(.top, 54)

                if let note {
                    Text(note)
                        .font(theme.body(size: 13))
                        .foregroundStyle(theme.warning)
                        .multilineTextAlignment(.center)
                        .padding(.top, 12)
                        .accessibilityIdentifier("first-run-reminder-note")
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 10) {
                if offersNothing {
                    SillPrimaryButton(title: "Continue", action: onDone)
                        .accessibilityIdentifier("first-run-reminder-continue")
                } else {
                    SillPrimaryButton(title: remindTitle) {
                        Task { await remind() }
                    }
                    .disabled(busy || offer == nil)
                    .accessibilityIdentifier("first-run-remind")

                    Button("No thanks", action: decline)
                        .font(theme.body(size: 17).weight(.semibold))
                        .foregroundStyle(SillTheme().pearlLabel)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(theme.text.opacity(0.08), in: Capsule())
                        .contentShape(Capsule())
                        .buttonStyle(PressButtonStyle())
                        .disabled(busy)
                        .accessibilityIdentifier("first-run-no-thanks")
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
        }
        .background { SillPearlGlow().ignoresSafeArea() }
        .background(theme.background.ignoresSafeArea())
    }

    /// The store answered, and there is no trial that will end.
    private var offersNothing: Bool { isVerified && offer == nil && !busy }

    private var remindTitle: String {
        guard let offer else { return "Remind me before it ends" }
        return "Remind me on \(offer.remindAt.formatted(.dateTime.month(.wide).day()))"
    }

    private var detail: String {
        guard let offer else {
            return isVerified
                ? "You can see your plan in Sill's Settings."
                : "Sill is checking your plan. If you're offline, tap No thanks and turn the reminder on later in Sill's Settings."
        }
        let end = offer.trialEnd.formatted(.dateTime.month(.wide).day())
        let isLead = TrialReminder.isLeadDaysReminder(
            offer.remindAt,
            expiry: offer.trialEnd,
            calendar: .current
        )
        let timing = isLead ? "We can remind you two days before." : "We can remind you before it ends."
        return "It is free until \(end). \(timing)"
    }

    private func remind() async {
        guard !busy else { return }
        guard !isSimulated else {
            onDone()
            return
        }
        guard let plan else { return }
        busy = true
        defer { busy = false }
        switch await plan.requestReminder() {
        case .scheduled:
            Telemetry.capture(SillEvent.reminderScheduled)
            onDone()
        case .blocked:
            note = "Notifications are off for Sill. Turn them on in iPhone Settings and tap Remind me again, or tap No thanks to go without a reminder."
        case .scheduleFailed, .cancelFailed:
            note = "Could not schedule the reminder. Try again, or tap No thanks to go without one."
        case .unverified:
            note = "Sill couldn't check your plan just now. Try again, or tap No thanks to go without a reminder."
        case .idle, .alreadySent:
            note = "There is no reminder to set right now. You can check it later in Sill's Settings."
        }
    }

    private func decline() {
        if !isSimulated, let plan {
            Task { await plan.declineReminder() }
        }
        onDone()
    }
}

// MARK: - Shared chrome

struct SillOnboardingTopBar: View {
    let progress: Double?
    let onBack: (() -> Void)?
    let onSkip: (() -> Void)?

    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 16) {
            if let onBack {
                SillRoundButton(symbol: "chevron.left", label: "Back", action: onBack)
                    .accessibilityIdentifier("first-run-back")
            } else {
                Color.clear.frame(width: 44, height: 44)
            }
            if let progress {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(theme.rule.opacity(0.65))
                            .frame(height: 3)
                        Capsule()
                            .fill(theme.accent)
                            .frame(width: max(6, proxy.size.width * CGFloat(progress)), height: 3)
                    }
                    .frame(maxHeight: .infinity)
                }
                .frame(height: 44)
                .accessibilityHidden(true)
            } else {
                Spacer(minLength: 0)
            }
            if let onSkip {
                Button("Skip", action: onSkip)
                    .font(theme.body(size: 17))
                    .foregroundStyle(theme.textMuted)
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityIdentifier("first-run-skip")
            } else {
                Color.clear.frame(width: 44, height: 44)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 14)
    }
}

/// The widget's own live values, so it looks the same on every step.
struct SillLiveValues {
    var weather: WeatherData?
    var health: HealthData?
    var web: [String: JSONValue]?
    var phone = PhoneValues()
    var state: WidgetInteractionState?

    func tile(_ design: WidgetDesign, _ size: WidgetSize) -> some View {
        SillWidgetTile(
            design: design, size: size, weather: weather, health: health,
            web: web, phone: phone, state: state
        )
        .frame(maxWidth: size == .small ? 170 : size == .medium ? 345 : size == .large ? 240 : 200)
        .shadow(color: .black.opacity(0.18), radius: 16, x: 0, y: 10)
    }
}

extension View {
    /// The tight semibold headline of the approved onboarding and paywall.
    func sillHeadline(size: CGFloat) -> some View { modifier(SillHeadline(size: size)) }
}

private struct SillHeadline: ViewModifier {
    let size: CGFloat
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content
            .font(theme.scaled(size, .title2, weight: .semibold))
            .tracking(size * -0.035)
            .foregroundStyle(theme.text)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The widget's own colour, fading into the screen. Used by the paywall and
/// the reminder step. Rose when there is no widget.
struct SillWidgetGlowBackground: View {
    let design: WidgetDesign?
    let size: WidgetSize?

    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    private var top: Color {
        if let design, let size { return design.glow(size, in: colorScheme) }
        return Color(hex: colorScheme == .dark ? 0x3B2429 : 0xF8C6C8)
    }

    /// Full-width tint, kept faint enough that the plan cards and CTA stay
    /// neutral. Dark mode blends a little more so the wash still reads.
    private var topOpacity: Double { colorScheme == .dark ? 0.30 : 0.20 }

    var body: some View {
        LinearGradient(
            stops: [
                .init(color: top.opacity(topOpacity), location: 0),
                .init(color: theme.surface.opacity(0), location: 0.44),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .background(theme.surface)
    }
}
