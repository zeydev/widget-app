import BillingKit
import DesignKit
import NotifyKit
import SharedStore
import SwiftUI
import UIKit
import WidgetCore

// MARK: - Welcome

struct SillOnboardingWelcomeView: View {
    let onContinue: () -> Void

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    private static let samples: [String: WidgetDesign] = Dictionary(
        uniqueKeysWithValues: ExampleLibrary.load().map { ($0.id, $0.design) }
    )

    private let leftColumn: [(String, WidgetSize)] = [
        ("countdown", .small), ("moon", .large), ("focus", .small),
    ]
    private let rightColumn: [(String, WidgetSize)] = [
        ("weather", .large), ("sunset-scene", .medium), ("steps", .small),
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                collage
                    .frame(maxHeight: 430)
                    .clipped()
                    .overlay(alignment: .bottom) {
                        LinearGradient(
                            colors: [theme.background.opacity(0), theme.background],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 86)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    }
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 10)
                    .accessibilityHidden(true)

                VStack(spacing: 10) {
                    Text("Every widget starts as a sentence.")
                        .font(theme.display(size: 30))
                        .foregroundStyle(theme.text)
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                    Text("Make your first one free. No account.")
                        .font(theme.body(size: 15))
                        .foregroundStyle(theme.textMuted)
                        .multilineTextAlignment(.center)
                    SillPrimaryButton(title: "Get started", action: onContinue)
                        .accessibilityIdentifier("first-run-get-started")
                        .padding(.top, 10)
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 20)
            }
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .background(theme.background.ignoresSafeArea())
        .onAppear {
            withAnimation(Motion.out(0.55, reduceMotion: reduceMotion)) { appeared = true }
        }
    }

    private var collage: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 12) {
                ForEach(leftColumn.indices, id: \.self) { index in
                    sample(leftColumn[index].0, size: leftColumn[index].1)
                }
            }
            .frame(maxWidth: .infinity)
            VStack(spacing: 12) {
                ForEach(rightColumn.indices, id: \.self) { index in
                    sample(rightColumn[index].0, size: rightColumn[index].1)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .rotationEffect(.degrees(-1.1))
        .scaleEffect(1.04)
    }

    @ViewBuilder
    private func sample(_ id: String, size: WidgetSize) -> some View {
        if let design = Self.samples[id], design.layout(for: size) != nil {
            SillWidgetTile(design: design, size: size)
                .shadow(color: .black.opacity(0.12), radius: 12, x: 0, y: 6)
        }
    }
}

// MARK: - Sentence

struct SillOnboardingSentenceView: View {
    let onBack: () -> Void
    let onSkip: () -> Void
    let onContinue: () -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            SillOnboardingTopBar(progress: 0.34, onBack: onBack, onSkip: onSkip)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Say it. Sill builds it.")
                        .font(theme.display(size: 28))
                        .foregroundStyle(theme.text)
                        .accessibilityAddTraits(.isHeader)
                    Text("Describe a widget in your own words.")
                        .font(theme.body(size: 16))
                        .foregroundStyle(theme.textMuted)
                        .padding(.top, 6)

                    HStack {
                        Spacer(minLength: 40)
                        Text("My next class, with the room")
                            .font(theme.body(size: 17))
                            .foregroundStyle(theme.text)
                            .padding(.horizontal, 15)
                            .padding(.vertical, 10)
                            .background(
                                SillTheme().chatFill,
                                in: RoundedRectangle(cornerRadius: 20, style: .continuous)
                            )
                    }
                    .padding(.top, 28)

                    SillOnboardingClassSample()
                        .frame(maxWidth: 280)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 24)

                    Text("Want it different? Say that too, and Sill changes it.")
                        .font(theme.body(size: 15))
                        .foregroundStyle(theme.textMuted)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
            SillPrimaryButton(title: "Build my first widget", action: onContinue)
                .accessibilityIdentifier("first-run-build-first")
                .padding(.horizontal, 24)
                .padding(.vertical, 8)
        }
        .background(theme.background.ignoresSafeArea())
    }
}

private struct SillOnboardingClassSample: View {
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Next class")
                .font(theme.body(size: 15).weight(.semibold))
                .foregroundStyle(theme.text)
            Spacer(minLength: 26)
            Text("Chemistry")
                .font(theme.body(size: 26).weight(.bold))
                .foregroundStyle(theme.text)
            Text("8:30 AM")
                .font(theme.body(size: 15).weight(.semibold))
                .foregroundStyle(SillOnboardingColor.orange)
            Text("Room 214")
                .font(theme.body(size: 14))
                .foregroundStyle(theme.textMuted)
        }
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: 152, alignment: .leading)
        .background(
            LinearGradient(
                colors: [theme.surface, SillOnboardingColor.warmCard],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 24, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(theme.rule, lineWidth: 0.5)
        }
        .shadow(color: .black.opacity(0.12), radius: 16, x: 0, y: 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Example widget: Next class, Chemistry, 8:30 AM, Room 214")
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
        return Array(repeating: GridItem(.flexible(), spacing: 12), count: count)
    }

    var body: some View {
        VStack(spacing: 0) {
            SillOnboardingTopBar(progress: 0.5, onBack: onBack, onSkip: onSkip)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Let's build your first widget")
                        .font(theme.display(size: 28))
                        .foregroundStyle(theme.text)
                        .accessibilityAddTraits(.isHeader)
                    Text("What size should this one be?")
                        .font(theme.body(size: 16))
                        .foregroundStyle(theme.textMuted)
                        .padding(.top, 6)

                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(choices) { choice in
                            sizeCard(choice)
                        }
                    }
                    .padding(.top, 24)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
            SillPrimaryButton(title: "Continue", action: onContinue)
                .accessibilityIdentifier("first-run-size-continue")
                .padding(.horizontal, 24)
                .padding(.vertical, 8)
        }
        .background(theme.background.ignoresSafeArea())
    }

    private func sizeCard(_ choice: WidgetSizeChoice) -> some View {
        let selected = selection == choice
        return Button {
            withAnimation(Motion.out(Motion.Duration.fast, reduceMotion: reduceMotion)) {
                selection = choice
            }
            HapticEngine.shared.play(.tap)
        } label: {
            VStack(spacing: 10) {
                SillOnboardingSizeDiagram(choice: choice, selected: selected)
                    .frame(height: 92)
                Text(choice.title)
                    .font(theme.body(size: 15).weight(selected ? .semibold : .regular))
                    .foregroundStyle(selected ? theme.text : theme.textMuted)
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 160)
            .background(
                selected ? theme.accent.opacity(0.08) : theme.surface,
                in: RoundedRectangle(cornerRadius: 20, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(
                        selected ? theme.accent : theme.rule,
                        lineWidth: selected ? 2 : 1
                    )
            }
            .overlay(alignment: .topTrailing) {
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .background(theme.accent, in: Circle())
                        .padding(8)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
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

    var body: some View {
        let dot = theme.textMuted.opacity(0.16)
        let fill = selected ? theme.accent : theme.textMuted.opacity(0.36)
        ZStack {
            LazyVGrid(
                columns: Array(repeating: GridItem(.fixed(11), spacing: 5), count: 4),
                spacing: 5
            ) {
                ForEach(0..<16, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(dot)
                        .frame(width: 11, height: 11)
                }
            }
            .frame(width: 61, height: 61)
            accentShape(fill: fill)
        }
        .frame(width: 90, height: 90)
        .background(
            theme.background.opacity(0.65),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func accentShape(fill: Color) -> some View {
        switch choice {
        case .small:
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(fill)
                .frame(width: 30, height: 30)
                .offset(x: -12, y: -16)
        case .medium:
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(fill)
                .frame(width: 58, height: 24)
                .offset(y: -8)
        case .large:
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(fill)
                .frame(width: 48, height: 48)
                .offset(y: 2)
        case .all:
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(fill)
                .frame(width: 52, height: 32)
        }
    }
}

// MARK: - First prompt

struct SillOnboardingPromptView: View {
    @Binding var prompt: String
    let sizeTitle: String
    let privacyURL: URL?
    let onBack: () -> Void
    let onSend: () -> Void

    @Environment(\.theme) private var theme
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focused: Bool

    private static let suggestions = [
        "My next class",
        "The moon tonight",
        "Air quality before a run",
    ]

    private var trimmed: String {
        prompt.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSend: Bool { !trimmed.isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            SillOnboardingTopBar(progress: 0.68, onBack: onBack, onSkip: nil)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("What do you want on your Home Screen?")
                        .font(theme.display(size: 28))
                        .foregroundStyle(theme.text)
                        .accessibilityAddTraits(.isHeader)
                    composer
                        .padding(.top, 18)
                    HStack(alignment: .firstTextBaseline) {
                        Text("Not sure? Tap one and edit it.")
                            .font(theme.body(size: 13))
                            .foregroundStyle(theme.textMuted)
                        Spacer(minLength: 8)
                        Text(sizeTitle)
                            .font(theme.body(size: 13).weight(.medium))
                            .foregroundStyle(theme.accent)
                    }
                    .padding(.top, 10)
                    suggestionChips
                        .padding(.top, 10)
                    privacyNote
                        .padding(.top, 18)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
        }
        .background(theme.background.ignoresSafeArea())
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                focused = true
            }
        }
    }

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField(
                "",
                text: $prompt,
                prompt: Text("A countdown to my Kyoto trip on January 4, with a red sun")
                    .foregroundStyle(theme.textMuted),
                axis: .vertical
            )
            .focused($focused)
            .font(theme.body(size: 17))
            .foregroundStyle(theme.text)
            .lineLimit(3...6)
            .textInputAutocapitalization(.sentences)
            .submitLabel(.send)
            .accessibilityLabel("Describe your first widget")
            .accessibilityIdentifier("first-run-prompt-field")

            Button(action: send) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(
                        canSend ? theme.accent : theme.textMuted.opacity(0.35),
                        in: Circle()
                    )
                    .contentShape(Circle())
            }
            .buttonStyle(PressButtonStyle())
            .disabled(!canSend)
            .accessibilityLabel("Build my widget")
            .accessibilityIdentifier("first-run-prompt-send")
            .padding(.bottom, 2)
        }
        .padding(14)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(focused ? theme.accent : theme.rule, lineWidth: focused ? 2 : 1)
        }
        .animation(Motion.out(Motion.Duration.fast, reduceMotion: reduceMotion), value: focused)
    }

    private var suggestionChips: some View {
        ViewThatFits(in: .horizontal) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    chip(Self.suggestions[0], index: 0)
                    chip(Self.suggestions[1], index: 1)
                }
                chip(Self.suggestions[2], index: 2)
            }
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(Self.suggestions.enumerated()), id: \.offset) { index, suggestion in
                    chip(suggestion, index: index)
                }
            }
        }
    }

    private func chip(_ text: String, index: Int) -> some View {
        Button {
            prompt = text
            focused = true
        } label: {
            Text(text)
                .font(theme.body(size: 15))
                .foregroundStyle(theme.text)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(theme.text.opacity(0.08), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(PressButtonStyle())
        .accessibilityHint("Fills the prompt. You can edit it before sending.")
        .accessibilityIdentifier("first-run-suggestion-\(index)")
    }

    private var privacyNote: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Your first widget is free to build. By sending, you agree that an AI provider gets what you type.")
                .font(theme.body(size: 12))
                .foregroundStyle(theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
            if let privacyURL {
                Button("Privacy") { openURL(privacyURL) }
                    .font(theme.body(size: 12).weight(.semibold))
                    .foregroundStyle(theme.accent)
                    .frame(minHeight: 32)
                    .accessibilityLabel("Privacy policy")
            }
        }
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
    let size: WidgetSize
    let weather: WeatherData?
    let health: HealthData?
    let web: [String: JSONValue]?
    let phone: PhoneValues
    let state: WidgetInteractionState?
    let onBack: () -> Void
    let onPutOnHomeScreen: () -> Void

    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(spacing: 16) {
                    SillHomeScreenMock(
                        design: design,
                        size: size,
                        isDark: colorScheme == .dark,
                        weather: weather,
                        health: health,
                        web: web,
                        phone: phone,
                        state: state
                    )
                    .frame(width: 276)
                    .accessibilityIdentifier("first-run-preview-home")

                    Text("Your widget is ready.")
                        .font(theme.display(size: 24))
                        .foregroundStyle(theme.text)
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("first-run-preview-title")
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 16)
                .frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(.top)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SillPrimaryButton(title: "Put it on my Home Screen", action: onPutOnHomeScreen)
                .accessibilityIdentifier("first-run-put-on-home-screen")
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .background(theme.background)
        }
        .background(theme.background.ignoresSafeArea())
    }

    private var header: some View {
        HStack(spacing: 12) {
            SillRoundButton(symbol: "chevron.left", label: "Back", plain: true, action: onBack)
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
    let trialEnd: Date?
    let onPlaced: () -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                SillWidgetTile(design: design, size: size)
                    .frame(maxWidth: size == .small ? 190 : 330)
                    .shadow(color: .black.opacity(0.15), radius: 16, x: 0, y: 8)
                    .padding(.top, 8)
                    .accessibilityIdentifier("first-run-placement-widget")

                Text(headline)
                    .font(theme.display(size: 28))
                    .foregroundStyle(theme.text)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("first-run-placement-title")

                Text(subtitle)
                    .font(theme.body(size: 16))
                    .foregroundStyle(theme.textMuted)
                    .multilineTextAlignment(.center)

                SillInstallGuide(design: design, size: size, showsHeader: false)
                    .padding(.top, 4)

                Text("Come back here when it is placed.")
                    .font(theme.body(size: 14))
                    .foregroundStyle(theme.textMuted)
                    .multilineTextAlignment(.center)
                    .padding(.top, 6)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SillPrimaryButton(title: "I placed it", action: onPlaced)
                .accessibilityIdentifier("first-run-placed")
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .background(theme.background)
        }
        .background(theme.background.ignoresSafeArea())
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
            return "Free until \(end). iPhone asks you to do this part yourself."
        }
        return "iPhone asks you to do this part yourself."
    }
}

// MARK: - Trial reminder

struct SillOnboardingReminderView: View {
    let design: WidgetDesign
    let size: WidgetSize
    let name: String
    let trialEnd: Date
    let reminderDate: Date
    let onDone: () -> Void

    @Environment(\.theme) private var theme
    @State private var busy = false
    @State private var note: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                SillWidgetTile(design: design, size: size)
                    .frame(maxWidth: size == .small ? 190 : 330)
                    .shadow(color: .black.opacity(0.15), radius: 16, x: 0, y: 8)
                    .padding(.top, 12)

                Text("\(name) is on your Home Screen.")
                    .font(theme.display(size: 28))
                    .foregroundStyle(theme.text)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("first-run-reminder-title")

                Text("Want a reminder before your trial ends?")
                    .font(theme.body(size: 20).weight(.semibold))
                    .foregroundStyle(theme.text)
                    .multilineTextAlignment(.center)
                    .padding(.top, 12)

                Text(detail)
                    .font(theme.body(size: 16))
                    .foregroundStyle(theme.textMuted)
                    .multilineTextAlignment(.center)

                if let note {
                    Text(note)
                        .font(theme.body(size: 13))
                        .foregroundStyle(theme.warning)
                        .multilineTextAlignment(.center)
                        .padding(.top, 4)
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
                SillPrimaryButton(title: "Remind me on \(reminderDate.formatted(.dateTime.month(.wide).day()))") {
                    Task { await remind() }
                }
                .disabled(busy)
                .accessibilityIdentifier("first-run-remind")

                Button("No thanks", action: onDone)
                    .font(theme.body(size: 17).weight(.semibold))
                    .foregroundStyle(theme.accent)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(theme.text.opacity(0.08), in: Capsule())
                    .contentShape(Capsule())
                    .buttonStyle(PressButtonStyle())
                    .disabled(busy)
                    .accessibilityIdentifier("first-run-no-thanks")
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .background(theme.background)
        }
        .background(theme.background.ignoresSafeArea())
    }

    private var detail: String {
        let end = trialEnd.formatted(.dateTime.month(.wide).day())
        let isLead = TrialReminder.isLeadDaysReminder(
            reminderDate,
            expiry: trialEnd,
            calendar: .current
        )
        let timing = isLead ? "We can remind you two days before." : "We can remind you before it ends."
        return "It is free until \(end). \(timing)"
    }

    private func remind() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        let permission = await Notify.requestPermission()
        switch permission {
        case .authorized, .provisional:
            do {
                try await Notify.schedule(
                    id: "sill.trial-reminder",
                    title: "Your Sill trial ends soon",
                    body: "\(name) stays saved. Your trial ends \(trialEnd.formatted(date: .long, time: .omitted)).",
                    at: reminderDate
                )
                onDone()
            } catch {
                note = "Could not schedule the reminder. Try again, or continue without one."
            }
        case .denied:
            note = "Notifications are off for Sill. Turn them on in iPhone Settings, or continue without a reminder."
        case .notDetermined:
            note = "Notifications weren't turned on. You can continue without a reminder."
        }
    }
}

// MARK: - Shared chrome

struct SillOnboardingTopBar: View {
    let progress: Double?
    let onBack: (() -> Void)?
    let onSkip: (() -> Void)?

    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 12) {
            if let onBack {
                SillRoundButton(symbol: "chevron.left", label: "Back", plain: true, action: onBack)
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
                            .fill(theme.text)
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
                    .font(theme.body(size: 15))
                    .foregroundStyle(theme.textMuted)
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityIdentifier("first-run-skip")
            } else {
                Color.clear.frame(width: 44, height: 44)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }
}

private enum SillOnboardingColor {
    static let warmCard = adaptive(light: 0xFFF1E4, dark: 0x2B2118)
    static let orange = adaptive(light: 0xC85A12, dark: 0xFFB06B)

    private static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let value = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((value >> 16) & 255) / 255,
                green: CGFloat((value >> 8) & 255) / 255,
                blue: CGFloat(value & 255) / 255,
                alpha: 1
            )
        })
    }
}
