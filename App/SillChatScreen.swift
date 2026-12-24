import AccountKit
import DesignKit
import PhotosUI
import SharedStore
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import WidgetCore

/// B1 create and chat-first edit screen. Layout and local UI state only: the
/// root owns the session and pushes either chat entry point on its navigation
/// stack. The leading button returns to the previous screen.
///
/// The session is the source of truth for the conversation. This view calls
/// `send()`, `retry()`, `editFailedPrompt()`, and `stop()` from closures and
/// handles focusing the composer and scrolling the transcript itself.
/// Starter actions fill the composer instead of sending, so the user can
/// change the wording first.
///
/// Accessibility identifiers: `widget-prompt`, `send-prompt`, `open-preview`,
/// `generation-loading`, `generation-error`, `retry-generation`,
/// `save-chat-widget`, `composer-plus`, `attach-camera`, `attach-photos`,
/// `attach-files`, and `remove-attachment`. The full preview screen keeps
/// `save-widget`.
struct SillChatScreen: View {
    @Bindable var session: SillChatSession
    var account: AccountService? = nil
    let onPreview: () -> Void
    let onSave: () -> Void
    /// Header title before a design names itself. Onboarding uses
    /// "Your first widget"; the normal chat keeps the default "New widget".
    var titleWhenEmpty: String? = nil
    /// Replaces the navigation dismiss when the chat is hosted outside a
    /// navigation stack, as in onboarding.
    var onExit: (() -> Void)? = nil
    /// First-run onboarding: back chevron, white canvas, and a Preview pill
    /// instead of Save.
    var isOnboarding: Bool = false
    /// Sill's closing line under a finished first widget.
    var onboardingNote: String? = nil

    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.colorScheme) private var systemAppearance
    @FocusState private var composerFocused: Bool
    /// Light or dark for the widget only. Nil follows the phone.
    @State private var widgetAppearance: ColorScheme?

    // Attach flow. The plus button toggles a glass pop-up with Camera,
    // Photos, and Files. A picked item becomes a chip above the composer;
    // sending with a chip and no typed prompt uses the chip as the prompt
    // until real image input lands. There is no mic button: dictation
    // comes from the native iOS keyboard.
    @State private var showAttachMenu = false
    @State private var attachmentName: String?
    @State private var attachmentAssetID: String?
    @State private var attachmentJPEG: Data?
    @State private var attachmentThumbnail: UIImage?
    @State private var showPhotoPicker = false
    @State private var photoItem: PhotosPickerItem?
    @State private var photoLoadTask: Task<Void, Never>?
    @State private var photoLoadGeneration = 0
    @State private var showCameraPicker = false
    @State private var cameraUnavailable = false
    @State private var showFileImporter = false

    private static let bottomAnchorID = "sill-chat-bottom"

    /// Shown on an empty create chat, from the approved mockup.
    private static let createStarters = [
        "The moon tonight",
        "Bitcoin price right now",
        "My steps today",
    ]

    /// Goes back one version at once, so it is sent on tap.
    private static let undoStarter = "Undo that"

    /// Shown after a first build, as follow-up edits.
    private static let editStarters = [
        "Make it simpler",
        "Make the text bigger",
        "Try different colors",
    ]

    private var titleText: String {
        if let design = session.design, !design.name.isEmpty { return design.name }
        if let titleWhenEmpty, !titleWhenEmpty.isEmpty { return titleWhenEmpty }
        if !session.title.isEmpty { return session.title }
        return session.isEditing ? "Edit widget" : "New widget"
    }

    private func exitScreen() {
        if let onExit { onExit() } else { dismiss() }
    }

    private var sizeLabelText: String {
        session.sizeLabel.isEmpty ? session.size.title : session.sizeLabel
    }

    /// Live snapshot weather for the widget being edited, if any.
    private var sessionWeather: WeatherData? {
        session.shownWeather
    }

    /// Live snapshot health for the widget being edited, if any.
    private var sessionHealth: HealthData? {
        session.shownHealth
    }

    /// Live snapshot web values for the widget being edited, if any.
    private var sessionWeb: [String: JSONValue]? {
        session.shownWeb
    }
    /// Calendar, music and the other phone values for this design.
    private var sessionPhone: PhoneValues { session.phoneValues }

    /// Live button interaction state for the widget being edited, if any.
    private var sessionState: WidgetInteractionState? {
        session.shownState
    }

    /// Chat fill and placeholder greys are `SillTheme` tokens (`chatFill` /
    /// `chatPlaceholder`); these aliases keep the call sites below unchanged.
    private var fillColor: Color { SillTheme().chatFill }
    private var placeholderColor: Color { SillTheme().chatPlaceholder }
    private var canvasBackground: Color { isOnboarding ? theme.surface : theme.background }
    private var usesBackChevron: Bool { session.isEditing || isOnboarding }

    private var trimmedPrompt: String {
        session.prompt.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSend: Bool {
        (!trimmedPrompt.isEmpty || attachmentName != nil) && !session.isGenerating
    }

    private var placeholderText: String {
        if session.question != nil { return "Type your answer" }
        if isOnboarding, session.errorMessage != nil { return "Or say it another way" }
        if session.isEditing || session.design != nil || session.isGenerating {
            return "Describe a change"
        }
        return "Describe a widget"
    }

    private var isEmptyState: Bool {
        session.turns.isEmpty
            && session.design == nil
            && !session.isGenerating
            && session.errorMessage == nil
    }

    private var suggestions: [String] {
        if session.isEditing || session.isGenerating || session.errorMessage != nil || session.question != nil {
            return []
        }
        if session.design != nil {
            return (session.canUndo ? [Self.undoStarter] : []) + Self.editStarters
        }
        if session.turns.isEmpty { return Self.createStarters }
        return []
    }

    private var buildingStatusText: String {
        session.design == nil ? "Building your widget" : "Updating your widget"
    }

    /// Doop shows "Checking" while the last pass reviews how the widget looks.
    private var generatingStageLabel: String {
        session.steps.last { $0.status == .running }?.id == "look" ? "Checking" : "Building"
    }

    var body: some View {
        // A custom header, not a system toolbar. On iOS 26 the system groups
        // leading and trailing bar items into glass pills that can overlap
        // the centered title. The Doop frames use plain glass circles and a
        // solid capsule Save button with the title centered between them.
        VStack(spacing: 0) {
            headerBar
            chatContent
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { session.refreshAllowance() }
        .onChange(of: session.entitlementSignature) { _, _ in
            session.refreshAllowance()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            session.refreshAllowance()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            session.refreshAllowance()
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $photoItem, matching: .images)
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            photoLoadGeneration += 1
            let generation = photoLoadGeneration
            photoLoadTask?.cancel()
            // @MainActor keeps the generation checks and the state writes
            // below atomic against removeAttachment() on the main actor.
            // The downsample itself runs detached: it is the expensive
            // part and must not block the main actor.
            photoLoadTask = Task { @MainActor in
                let data: Data?
                do {
                    data = try await item.loadTransferable(type: Data.self)
                } catch {
                    data = nil
                }
                // A newer pick or removing the chip superseded this load.
                // That path already cleared or replaced the selection, so
                // a stale load must not set the chip back or clear the
                // newer pick.
                guard generation == photoLoadGeneration, !Task.isCancelled else { return }
                // Clear the selection when the load completes so picking
                // the same asset again fires this handler again.
                photoItem = nil
                photoLoadTask = nil
                guard let data, !data.isEmpty else { return }
                let jpeg = await Task.detached(priority: .userInitiated) {
                    PhotoEncoding.downsampledJPEG(from: data)
                }.value
                guard generation == photoLoadGeneration, !Task.isCancelled else { return }
                if let jpeg {
                    applyAdoption(jpeg: jpeg, id: UUID().uuidString.lowercased(), name: "Photo")
                } else {
                    applyUnadopted(name: "Photo")
                }
            }
        }
        .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.data, .image]) { result in
            if case let .success(url) = result {
                // The security scope starts here and stops in a defer
                // inside the detached downsample, balanced around the
                // work that reads the file. The file is never loaded
                // whole into memory: ImageIO opens it by URL.
                let accessing = url.startAccessingSecurityScopedResource()
                let name = url.lastPathComponent
                adoptJPEG(name: name) {
                    defer {
                        if accessing { url.stopAccessingSecurityScopedResource() }
                    }
                    return PhotoEncoding.downsampledJPEG(fromURL: url)
                }
            }
        }
        .sheet(isPresented: $showCameraPicker) {
            SillCameraPicker { image in
                guard let data = image.jpegData(compressionQuality: 0.85) else { return }
                adoptJPEG(name: "Photo") {
                    PhotoEncoding.downsampledJPEG(from: data)
                }
            }
        }
        .alert("Camera is not available", isPresented: $cameraUnavailable) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("This device has no camera, or Sill does not have permission to use it.")
        }
        .onChange(of: composerFocused) { _, focused in
            if focused { showAttachMenu = false }
        }
    }

    // MARK: Toolbar

    private var headerBar: some View {
        Group {
            if textSize.isAccessibilitySize {
                VStack(spacing: 6) {
                    headerButtons
                    headerTitle
                        .padding(.horizontal, 8)
                }
            } else {
                ZStack {
                    headerTitle
                        .padding(.horizontal, 104)
                    headerButtons
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .background(canvasBackground.ignoresSafeArea(edges: .top))
    }

    private var headerTitle: some View {
        VStack(spacing: 1) {
            Text(titleText)
                .font(theme.body(size: 17).weight(.semibold))
                .foregroundStyle(theme.text)
                .multilineTextAlignment(.center)
                .lineLimit(textSize.isAccessibilitySize ? 2 : 1)
                .minimumScaleFactor(0.85)
            Text(sizeLabelText)
                .font(theme.body(size: 12))
                .foregroundStyle(theme.textMuted)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var hidesLeadingHeaderButton: Bool {
        isOnboarding && session.canSave
    }

    private var headerButtons: some View {
        HStack(alignment: .center, spacing: 12) {
            if !hidesLeadingHeaderButton {
                SillRoundButton(
                    symbol: usesBackChevron ? "chevron.left" : "xmark",
                    label: usesBackChevron ? "Back" : "Close"
                ) {
                    exitScreen()
                }
            }
            Spacer(minLength: 0)
            if session.canSave {
                if isOnboarding { previewHeaderButton } else { saveButton }
            }
        }
        .accessibilitySortPriority(1)
    }

    private var headerCapsuleButton: some View {
        Text("Preview")
            .font(theme.body(size: 17).weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .frame(minHeight: 44)
            .background(SillTheme().actionFill, in: Capsule())
            .contentShape(Capsule())
    }

    private var previewHeaderButton: some View {
        Button { onPreview() } label: { headerCapsuleButton }
            .buttonStyle(PressButtonStyle())
            .accessibilityLabel("Preview widget")
            .accessibilityIdentifier("preview-chat-widget")
    }

    private var saveButton: some View {
        Button { onSave() } label: {
            Text("Save")
                .font(theme.body(size: 17).weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .frame(minHeight: 44)
                .background(SillTheme().actionFill, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(PressButtonStyle())
        .accessibilityLabel("Save widget")
        .accessibilityIdentifier("save-chat-widget")
    }

    // MARK: Transcript

    private var chatContent: some View {
        GeometryReader { proxy in
            ScrollViewReader { scrollProxy in
                ScrollView {
                    transcript(proxyHeight: proxy.size.height)
                }
                .scrollIndicators(.hidden)
                // Dragging the chat dismisses the keyboard, and so does
                // tapping anywhere in the transcript. The tap gesture is
                // simultaneous so card buttons keep working. Edit sentence
                // re-raises focus on the next runloop so it wins over this
                // handler regardless of action ordering. The gesture only
                // clears keyboard focus, never the attach menu: it can
                // also fire for taps on the composer in the bottom inset,
                // which would race the plus button and close the menu it
                // just opened. The menu closes on toggle, row selection,
                // field focus, or send.
                .scrollDismissesKeyboard(.interactively)
                .simultaneousGesture(
                    TapGesture().onEnded {
                        composerFocused = false
                    }
                )
                .background(canvasBackground.ignoresSafeArea())
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    composerArea
                }
                .task {
                    guard !session.turns.isEmpty else { return }
                    scrollProxy.scrollTo(Self.bottomAnchorID, anchor: .bottom)
                    // Once more when the widget has its real height.
                    try? await Task.sleep(for: .milliseconds(150))
                    scrollProxy.scrollTo(Self.bottomAnchorID, anchor: .bottom)
                }
                .onChange(of: session.turns.count) { _, _ in
                    scrollToBottom(scrollProxy)
                }
                .onChange(of: session.isGenerating) { _, _ in
                    scrollToBottom(scrollProxy)
                }
                .onChange(of: session.steps.count) { _, _ in
                    scrollToBottom(scrollProxy)
                }
                .onChange(of: session.errorMessage) { _, _ in
                    scrollToBottom(scrollProxy)
                }
                .onChange(of: session.design) { _, _ in
                    scrollToBottom(scrollProxy)
                }
            }
        }
    }

    private var isBeforeFirstEdit: Bool { session.isEditing && session.turns.isEmpty }

    private func transcript(proxyHeight: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            // The widget to change comes first. After that the newest one sits
            // under the newest reply, like in a new chat.
            if isBeforeFirstEdit, let design = session.design {
                pinnedDesignCard(design)
            }

            if isEmptyState {
                emptyHero
                    .padding(.top, textSize.isAccessibilitySize ? 8 : proxyHeight * 0.24)
            }

            ForEach(session.turns) { turn in
                turnView(turn)
            }

            if !isBeforeFirstEdit {
                if let design = session.design {
                    // Above the widget, so a tall one cannot push it off screen.
                    if !session.isGenerating, session.question == nil {
                        SillAccessCard(bindings: design.bindings) { session.reloadLive() }
                        if session.missing != nil, let last = session.lastSentence {
                            SillConnectCard(prompt: last, account: account) {
                                guard session.prompt.isEmpty else { return }
                                session.prompt = last
                                session.send()
                            }
                        }
                    }
                    buildCard(design: design)
                    if let onboardingNote, !session.isGenerating, session.question == nil, session.errorMessage == nil {
                        Text(onboardingNote)
                            .font(theme.body(size: 17))
                            .foregroundStyle(theme.text)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else if session.isGenerating {
                    buildingCard
                }
            }

            if session.errorMessage != nil {
                if isOnboarding { onboardingError } else { errorCard }
            }

            Color.clear
                .frame(height: 1)
                .id(Self.bottomAnchorID)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(minHeight: isEmptyState ? proxyHeight : 0, alignment: .top)
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        withAnimation(Motion.inOut(Motion.Duration.standard, reduceMotion: reduceMotion)) {
            proxy.scrollTo(Self.bottomAnchorID, anchor: .bottom)
        }
    }

    // MARK: Empty state

    private var emptyHero: some View {
        VStack(spacing: 16) {
            SillChatMarkView()
            Text("Tell me what you want on your Home Screen. A sentence is enough.")
                // One step down at accessibility sizes so the whole hero
                // fits above the suggestion row without scrolling.
                .font(theme.body(size: textSize.isAccessibilitySize ? 17 : 20).weight(.semibold))
                .foregroundStyle(theme.text)
                .multilineTextAlignment(.center)
                .frame(maxWidth: textSize.isAccessibilitySize ? 340 : 320)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
    }

    // MARK: Turns

    private func turnView(_ turn: WidgetChatTurn) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 0) {
                Spacer(minLength: 56)
                VStack(alignment: .trailing, spacing: 6) {
                    if let picture = session.pictures[turn.id] {
                        Image(uiImage: picture)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 112, height: 112)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .accessibilityLabel("Attached picture")
                    }
                    Text(turn.prompt)
                        .font(theme.body(size: 17))
                        .foregroundStyle(theme.text)
                        .padding(.horizontal, 15)
                        .padding(.vertical, 10)
                        .background(fillColor, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
            }

            if turn.id == session.turns.last?.id, !session.steps.isEmpty {
                SillBuildSteps(
                    steps: session.steps, isBuilding: session.isGenerating,
                    started: session.buildStarted, seconds: session.buildSeconds
                )
                if isOnboarding, session.isGenerating {
                    Text("Usually about a minute.")
                        .font(theme.body(size: 13))
                        .foregroundStyle(theme.textMuted)
                }
            }

            if let reply = turn.reply {
                Text(reply)
                    .font(theme.body(size: 17))
                    .foregroundStyle(theme.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if turn.id == session.turns.last?.id, let question = session.question, !question.options.isEmpty {
                answerOptions(question)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .id(turn.id)
    }

    /// Likely answers to a question from Sill. One tap sends it. Typing
    /// another answer always works.
    private func answerOptions(_ question: ChatQuestion) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(question.options, id: \.self) { option in
                Button {
                    composerFocused = false
                    session.prompt = option
                    session.send()
                } label: {
                    Text(option)
                        .font(theme.body(size: 17).weight(.medium))
                        .foregroundStyle(theme.text)
                        .multilineTextAlignment(.leading)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                        .background(fillColor, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(PressButtonStyle())
                .accessibilityHint("Sends this answer.")
            }
        }
        .padding(.top, 2)
    }

    // MARK: Build cards

    private func designName(_ design: WidgetDesign) -> String {
        design.name.isEmpty ? titleText : design.name
    }

    @ViewBuilder private func buildCard(design: WidgetDesign) -> some View {
        if session.isGenerating {
            buildCardContent(design: design, building: true)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(buildingStatusText)
                .accessibilityIdentifier("generation-loading")
        } else {
            Button { onPreview() } label: {
                buildCardContent(design: design, building: false)
            }
            .buttonStyle(PressButtonStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Open preview, \(designName(design))")
            .accessibilityIdentifier("open-preview")
            // Beside the button, not in it, so a tap here never opens the preview.
            .overlay(alignment: .topTrailing) { appearanceToggle }
        }
    }

    /// Shows the widget as it looks in the other mode. The app stays as it is.
    private var appearanceToggle: some View {
        let isDark = (widgetAppearance ?? systemAppearance) == .dark
        return Button {
            widgetAppearance = isDark ? .light : .dark
        } label: {
            Image(systemName: isDark ? "sun.max" : "moon")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(theme.accent)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.trailing, 4)
        .accessibilityLabel(isDark ? "Show widget in light mode" : "Show widget in dark mode")
        .accessibilityIdentifier("widget-appearance")
    }

    private func buildCardContent(design: WidgetDesign, building: Bool) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text(designName(design))
                    .font(theme.body(size: 15).weight(.semibold))
                    .foregroundStyle(theme.text)
                    .lineLimit(1)
                Spacer(minLength: 8)
                if building {
                    ProgressView()
                        .controlSize(.small)
                        .tint(theme.accent)
                    Text(generatingStageLabel)
                        .font(theme.body(size: 13).weight(.semibold))
                        .foregroundStyle(theme.accent)
                } else {
                    Text(sizeLabelText)
                        .font(theme.body(size: 13))
                        .foregroundStyle(theme.textMuted)
                        // Room for the light and dark button.
                        .padding(.trailing, 36)
                }
            }
            .padding(.horizontal, 4)
            .padding(.top, 2)
            .padding(.bottom, 10)

            SillWidgetTile(design: design, size: session.size, appearance: widgetAppearance, weather: sessionWeather, health: sessionHealth, web: sessionWeb, phone: sessionPhone, state: sessionState)
                .frame(maxWidth: session.size == .small ? 220 : .infinity, alignment: .center)
                .opacity(building ? 0.55 : 1)
                .saturation(building ? 0.6 : 1)

            exampleNote(design)

            if !building {
                HStack(spacing: 6) {
                    Text("Open preview")
                        .font(theme.body(size: 15).weight(.medium))
                        .foregroundStyle(theme.accent)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(theme.body(size: 13).weight(.semibold))
                        .foregroundStyle(theme.accent)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 4)
                .padding(.top, 12)
                .padding(.bottom, 2)
            }
        }
        .padding(12)
        .sillCardChrome()
    }

    /// Without live weather the renderer draws example weather. Say so.
    @ViewBuilder private func exampleNote(_ design: WidgetDesign) -> some View {
        if design.bindings?.weather != nil, sessionWeather == nil {
            Text(session.isLoadingLive ? "Loading live weather" : "Example weather. The live weather could not load.")
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
                .padding(.top, 8)
        }
        // Allowed, but nothing there: dashes alone look like a fault.
        if design.bindings?.music != nil, !session.isLoadingLive, !session.isGenerating,
           let music = sessionPhone.music, music.status == "ok", music.items.isEmpty {
            Text("Apple Music has no recent songs on this iPhone. Sill can't see what you play in Spotify or other apps.")
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
                .padding(.top, 8)
        }
    }

    /// First build, before any design exists. The header and outline match
    /// the build card so the result lands in the same place.
    private var buildingCard: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Text(titleText)
                    .font(theme.body(size: 15).weight(.semibold))
                    .foregroundStyle(theme.text)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(generatingStageLabel)
                    .font(theme.body(size: 13).weight(.semibold))
                    .foregroundStyle(theme.accent)
            }
            .padding(.horizontal, 4)

            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(fillColor)
                ProgressView()
                    .tint(theme.accent)
            }
            .frame(height: session.size == .large ? 240 : 170)
        }
        .padding(12)
        // The loading identifier lives here during a first build, on the
        // build card while refining. They never show at the same time.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Building your widget")
        .accessibilityIdentifier("generation-loading")
        .sillCardChrome()
    }

    /// The widget to change, at the top of an edit chat.
    private func pinnedDesignCard(_ design: WidgetDesign) -> some View {
        Button { onPreview() } label: {
            pinnedDesignContent(design)
        }
        .buttonStyle(PressButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview \(designName(design))")
        .accessibilityIdentifier("open-preview")
        // In front of the name, clear of the widget above.
        .overlay(alignment: .bottomLeading) { appearanceToggle.offset(y: 4) }
    }

    private func pinnedDesignContent(_ design: WidgetDesign) -> some View {
        VStack(spacing: 0) {
            SillWidgetTile(design: design, size: session.size, appearance: widgetAppearance, weather: sessionWeather, health: sessionHealth, web: sessionWeb, phone: sessionPhone, state: sessionState)
                .frame(maxWidth: session.size == .small ? 220 : .infinity, alignment: .center)

            HStack(spacing: 6) {
                Text(designName(design))
                    .font(theme.body(size: 13))
                    .foregroundStyle(theme.textMuted)
                    .lineLimit(1)
                    // Room for the light and dark button.
                    .padding(.leading, 28)
                Spacer(minLength: 8)
                Text("Preview")
                    .font(theme.body(size: 13).weight(.medium))
                    .foregroundStyle(theme.accent)
                Image(systemName: "chevron.right")
                    .font(theme.body(size: 11).weight(.semibold))
                    .foregroundStyle(theme.accent)
                    .accessibilityHidden(true)
            }
            .padding(.top, 10)
        }
        .padding(.horizontal, 12)
        .padding(.top, 14)
        .padding(.bottom, 10)
        .sillCardChrome(radius: 24)
    }

    // MARK: Loading and error

    private var errorCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle")
                    .font(theme.body(size: 20).weight(.semibold))
                    .foregroundStyle(theme.danger)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Sill could not finish this widget")
                        .font(theme.body(size: 17).weight(.semibold))
                        .foregroundStyle(theme.text)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("generation-error")
                    if let message = session.errorMessage {
                        Text(message)
                            .font(theme.body(size: 15))
                            .foregroundStyle(theme.textMuted)
                    }
                }
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { recoveryActions }
                    .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 8) { recoveryActions }
            }
            .padding(.leading, 32)
        }
        .padding(16)
        .sillCardChrome()
    }

    private var onboardingError: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("That one didn't finish. Your sentence is saved, so you can try it again as it is.")
                .font(theme.body(size: 17))
                .foregroundStyle(theme.text)
                .accessibilityIdentifier("generation-error")
            // A daily limit or a missing connection needs its own words.
            if let message = session.errorMessage {
                Text(message)
                    .font(theme.body(size: 15))
                    .foregroundStyle(theme.textMuted)
            }
            SillPrimaryButton(title: "Try again") { session.retry() }
                .accessibilityIdentifier("retry-generation")
        }
    }

    @ViewBuilder private var recoveryActions: some View {
        Button { session.retry() } label: {
            Label("Try again", systemImage: "arrow.clockwise")
                .font(theme.body(size: 15).weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(SillTheme().actionFill, in: Capsule())
        }
        .buttonStyle(PressButtonStyle())
        .accessibilityIdentifier("retry-generation")

        Button {
            session.editFailedPrompt()
            DispatchQueue.main.async { composerFocused = true }
        } label: {
            Text("Edit sentence")
                .font(theme.body(size: 15).weight(.medium))
                .foregroundStyle(theme.text)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(fillColor, in: Capsule())
        }
        .buttonStyle(PressButtonStyle())
    }

    // MARK: Composer

    private var composerArea: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !suggestions.isEmpty {
                suggestionsRow
                    .transition(.opacity)
            }
            if let attachmentName {
                attachmentChip(attachmentName)
                    .transition(.opacity)
            }
            if let blocked = session.allowanceBlockMessage {
                allowanceNotice(blocked, blocked: true)
            } else if let warning = session.allowanceWarningText {
                allowanceNotice(warning, blocked: false)
            }
            composerRow
                .padding(.horizontal, 16)
        }
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(canvasBackground)
        .animation(
            Motion.inOut(Motion.Duration.fast, reduceMotion: reduceMotion),
            value: suggestions.isEmpty
        )
        .animation(
            Motion.inOut(Motion.Duration.fast, reduceMotion: reduceMotion),
            value: attachmentName != nil
        )
        .animation(
            Motion.inOut(Motion.Duration.fast, reduceMotion: reduceMotion),
            value: showAttachMenu
        )
    }

    private func allowanceNotice(_ text: String, blocked: Bool) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: blocked ? "exclamationmark.circle" : "info.circle")
                .font(theme.body(size: 13).weight(.semibold))
                .foregroundStyle(theme.warning)
                .accessibilityHidden(true)
            Text(text)
                .font(theme.body(size: 13))
                .foregroundStyle(blocked ? theme.text : theme.warning)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(blocked ? "allowance-blocked" : "allowance-warning")
    }

    /// Runs a downsample off the main actor, then applies the result on
    /// the main actor unless a newer pick or chip removal superseded it.
    /// Bumping the generation here also supersedes any photo load still
    /// in flight, so the newest attach always wins.
    private func adoptJPEG(name: String, downsample: @escaping @Sendable () -> Data?) {
        photoLoadGeneration += 1
        let generation = photoLoadGeneration
        photoLoadTask?.cancel()
        photoLoadTask = Task { @MainActor in
            let jpeg = await Task.detached(priority: .userInitiated) { downsample() }.value
            guard generation == photoLoadGeneration, !Task.isCancelled else { return }
            photoLoadTask = nil
            if let jpeg {
                applyAdoption(jpeg: jpeg, id: UUID().uuidString.lowercased(), name: name)
            } else {
                applyUnadopted(name: name)
            }
        }
    }

    /// Stages a downsampled photo as the chip. No file is written here:
    /// removing the chip or picking a different photo before send never
    /// writes anything, so there is nothing to clean up. The file write
    /// happens at send time (see `trailingButton`), and the JPEG bytes
    /// plus id wait in state until then. The chip thumbnail is decoded
    /// once here and stored, so rendering the chip never re-decodes.
    private func applyAdoption(jpeg: Data, id: String, name: String) {
        attachmentName = name
        attachmentAssetID = id
        attachmentJPEG = jpeg
        attachmentThumbnail = thumbnailImage(fromJPEG: jpeg)
    }

    /// Fallback chip for bytes that could not be downsampled: the name
    /// still shows and the send still prompts from it, but no photo is
    /// featured. This is the text-only path, unchanged.
    private func applyUnadopted(name: String) {
        attachmentName = name
        attachmentAssetID = nil
        attachmentJPEG = nil
        attachmentThumbnail = nil
    }

    /// One bounded decode for the chip thumbnail, shrunk to at most 112px
    /// so the chip never holds a full-size decoded bitmap.
    private func thumbnailImage(fromJPEG jpeg: Data) -> UIImage? {
        guard let image = UIImage(data: jpeg) else { return nil }
        let maxSide: CGFloat = 112
        let longest = max(image.size.width, image.size.height)
        guard longest > maxSide else { return image }
        let scale = maxSide / longest
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    /// Removes the chip and cancels any photo load still in flight, so it
    /// cannot bring the chip back when it finishes. Bumping the generation
    /// also makes the load's completion check fail even if the underlying
    /// transfer ignores cancellation.
    private func removeAttachment() {
        photoLoadGeneration += 1
        photoLoadTask?.cancel()
        photoLoadTask = nil
        photoItem = nil
        attachmentName = nil
        attachmentAssetID = nil
        attachmentJPEG = nil
        attachmentThumbnail = nil
    }

    private func attachmentChip(_ name: String) -> some View {
        HStack(spacing: 8) {
            if let attachmentThumbnail {
                Image(uiImage: attachmentThumbnail)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 28, height: 28)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            } else {
                Image(systemName: "paperclip")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(theme.textMuted)
            }
            Text(name)
                .font(theme.body(size: 15).weight(.medium))
                .foregroundStyle(theme.text)
                .lineLimit(1)
            Button {
                removeAttachment()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.textMuted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressButtonStyle())
            .accessibilityLabel("Remove attachment")
            .accessibilityIdentifier("remove-attachment")
        }
        .padding(.leading, 14)
        .padding(.trailing, 2)
        .background(fillColor, in: Capsule())
        .padding(.horizontal, 16)
    }

    private var suggestionsRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(suggestions, id: \.self) { suggestion in
                    Button {
                        session.prompt = suggestion
                        if suggestion == Self.undoStarter {
                            session.send()
                        } else {
                            composerFocused = true
                        }
                    } label: {
                        Text(suggestion)
                            .font(theme.body(size: 15))
                            .foregroundStyle(theme.text)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 44)
                            .background(fillColor, in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(PressButtonStyle())
                    .accessibilityHint(suggestion == Self.undoStarter
                        ? "Goes back to the version before your last change."
                        : "Fills the message box. Nothing is sent yet.")
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private var composerRow: some View {
        innerComposerRow
            // The pop-up floats above the composer instead of pushing the
            // transcript up. It anchors to the leading edge, under the plus
            // button, and clears it by the button height plus spacing.
            .overlay(alignment: .bottomLeading) {
                if showAttachMenu {
                    attachMenu
                        .padding(.bottom, 56)
                        .transition(.opacity.combined(with: .offset(y: 6)))
                }
            }
    }

    @ViewBuilder private var innerComposerRow: some View {
        if #available(iOS 26, *) {
            GlassEffectContainer(spacing: 8) { composerInner }
        } else {
            composerInner
        }
    }

    private var attachMenu: some View {
        VStack(alignment: .leading, spacing: 2) {
            attachRow(symbol: "camera", title: "Camera") { openCamera() }
            attachRow(symbol: "photo", title: "Photos") { showPhotoPicker = true }
            attachRow(symbol: "folder", title: "Files") { showFileImporter = true }
        }
        .frame(width: 264, alignment: .leading)
        .padding(8)
        .sillGlass(in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 24, x: 0, y: 10)
        // No identifier on the container: SwiftUI cascades it into every
        // child element, overriding the row buttons' own identifiers in
        // the accessibility tree (seen in a UI test hierarchy dump).
    }

    private func attachRow(symbol: String, title: String, action: @escaping () -> Void) -> some View {
        Button {
            showAttachMenu = false
            action()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(theme.text)
                    .frame(width: 38, height: 38)
                    .background(fillColor, in: Circle())
                Text(title)
                    .font(theme.body(size: 17).weight(.semibold))
                    .foregroundStyle(theme.text)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressButtonStyle())
        .accessibilityIdentifier("attach-\(title.lowercased())")
    }

    private func openCamera() {
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            showCameraPicker = true
        } else {
            cameraUnavailable = true
        }
    }

    private func toggleAttachMenu() {
        if showAttachMenu {
            showAttachMenu = false
        } else {
            composerFocused = false
            showAttachMenu = true
        }
    }

    @ViewBuilder private var composerInner: some View {
        // At accessibility sizes the field text is several times larger, so
        // the plus button stacks above the field and the field gets the
        // full width instead of truncating the placeholder sooner.
        if textSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) {
                composerPlusButton
                composerField
            }
        } else {
            HStack(alignment: .bottom, spacing: 8) {
                composerPlusButton
                composerField
            }
        }
    }

    private var composerPlusButton: some View {
        // Tinted Liquid Glass marks this as the composer's primary action.
        // Tapping again (now an xmark) closes the attach pop-up.
        SillRoundButton(
            symbol: showAttachMenu ? "xmark" : "plus",
            label: showAttachMenu ? "Close attachments" : "Attach a photo or file",
            tinted: true
        ) {
            toggleAttachMenu()
        }
        .accessibilityIdentifier("composer-plus")
    }

    private var composerField: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField(
                placeholderText, text: $session.prompt,
                prompt: Text(placeholderText).foregroundStyle(placeholderColor),
                axis: .vertical
            )
                .focused($composerFocused)
                .font(theme.body(size: 17))
                .foregroundStyle(theme.text)
                .lineLimit(1...5)
                .padding(.leading, 16)
                .padding(.vertical, 12)
                .accessibilityLabel(placeholderText)
                .accessibilityIdentifier("widget-prompt")

            trailingButton
                .padding(.trailing, 4)
                .padding(.bottom, 4)
        }
        .sillGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    @ViewBuilder private var trailingButton: some View {
        if session.isGenerating {
            Button { session.stop() } label: {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(theme.background)
                    .frame(width: 14, height: 14)
                    .frame(width: 36, height: 36)
                    .background(theme.text, in: Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressButtonStyle())
            .accessibilityLabel("Stop generating")
        } else if trimmedPrompt.isEmpty && attachmentName == nil {
            // Typing only. No mic button: dictation comes from the native
            // iOS keyboard when it is up. The clear slot keeps the field
            // trailing padding stable.
            Color.clear
                .frame(width: 36, height: 36)
                .frame(width: 44, height: 44)
                .accessibilityHidden(true)
        } else {
            Button {
                composerFocused = false
                showAttachMenu = false
                if trimmedPrompt.isEmpty, let attachmentName {
                    session.prompt = "Make a widget from \(attachmentName)"
                }
                // Write-at-send: adopting a photo only staged its bytes
                // in memory, so removing the chip or re-picking before
                // send never wrote a file. Write now, and feature the
                // photo only when the write succeeds; on failure the
                // retained featured id is left untouched and the send
                // proceeds without featuring a photo that was never
                // stored. A file written here whose generation is then
                // stopped is swept as an orphan at next publish.
                if let attachmentAssetID, let attachmentJPEG,
                   let assetStore = AssetStore(appGroup: Bundle.main.appGroupID) {
                    do {
                        try assetStore.writeAsset(id: attachmentAssetID, jpeg: attachmentJPEG)
                        session.featuredAssetID = attachmentAssetID
                        session.attachedThumbnail = attachmentThumbnail
                    } catch {
                        // Text-only send: nothing was stored, nothing is featured.
                    }
                }
                if attachmentName != nil { session.attachedUnreadable = attachmentAssetID == nil }
                // Sending consumes the chip; cancel any load still in
                // flight so it cannot bring the chip back afterwards.
                removeAttachment()
                session.send()
            } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Color.white)
                    .frame(width: 36, height: 36)
                    .background(theme.accent, in: Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressButtonStyle())
            .accessibilityLabel("Send prompt")
            .accessibilityIdentifier("send-prompt")
        }
    }
}

// MARK: - Build steps

/// What Sill is doing, as it does it. Collapses to one line when finished.
private struct SillBuildSteps: View {
    let steps: [BuildStep]
    let isBuilding: Bool
    let started: Date?
    let seconds: Int?

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isExpanded = false

    private var visible: [BuildStep] {
        if isBuilding { return Array(steps.suffix(5)) }
        return isExpanded ? steps : []
    }

    private var summary: String {
        let count = steps.count == 1 ? "1 step" : "\(steps.count) steps"
        guard let seconds else { return count }
        let time = seconds < 60 ? "\(seconds)s" : "\(seconds / 60)m \(seconds % 60)s"
        return "\(count) in \(time)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if isBuilding {
                HStack(spacing: 6) {
                    Text("Working")
                    if let started { Text(started, style: .timer).monospacedDigit() }
                }
                .font(theme.body(size: 13).weight(.semibold))
                .foregroundStyle(theme.textMuted)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Working")
            } else {
                Button {
                    withAnimation(Motion.out(Motion.Duration.fast, reduceMotion: reduceMotion)) {
                        isExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(summary)
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 11, weight: .semibold))
                            .accessibilityHidden(true)
                    }
                    .font(theme.body(size: 13).weight(.semibold))
                    .foregroundStyle(theme.textMuted)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(isExpanded ? "Hides the build steps" : "Shows the build steps")
                .accessibilityIdentifier("build-steps")
            }
            ForEach(visible) { step in
                HStack(alignment: .top, spacing: 8) {
                    // As tall as the first line, so spinners and checks line up.
                    Text(verbatim: " ").font(theme.body(size: 15)).frame(width: 16)
                        .overlay { icon(step.status) }
                    Text(step.label)
                        .font(theme.body(size: 15))
                        .foregroundStyle(step.status == .running ? theme.text : theme.textMuted)
                        .lineLimit(2)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(accessibilityText(step))
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(Motion.out(Motion.Duration.fast, reduceMotion: reduceMotion), value: steps)
    }

    @ViewBuilder private func icon(_ status: BuildStep.Status) -> some View {
        switch status {
        case .running:
            ProgressView().controlSize(.mini).tint(theme.accent)
        case .done:
            Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(theme.accent)
        case .failed:
            Image(systemName: "minus").font(.system(size: 11, weight: .bold)).foregroundStyle(theme.textMuted)
        }
    }

    private func accessibilityText(_ step: BuildStep) -> String {
        switch step.status {
        case .running: "\(step.label), in progress"
        case .done: "\(step.label), done"
        case .failed: "\(step.label), no result"
        }
    }
}

// MARK: - Card chrome

/// The surface, hairline stroke, and hit shape every chat card shares.
private struct SillCardChrome: ViewModifier {
    let radius: CGFloat
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content
            .background(theme.surface, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(theme.rule, lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

private extension View {
    func sillCardChrome(radius: CGFloat = 24) -> some View {
        modifier(SillCardChrome(radius: radius))
    }
}

// MARK: - Camera picker

/// Minimal camera bridge for the attach pop-up. The captured image is
/// downsampled and stored as a featured-photo asset (#48) when sent;
/// generation-input pixels remain #31.
private struct SillCameraPicker: UIViewControllerRepresentable {
    var onImage: (UIImage) -> Void

    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onImage: onImage, dismiss: dismiss)
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let onImage: (UIImage) -> Void
        private let dismiss: DismissAction

        init(onImage: @escaping (UIImage) -> Void, dismiss: DismissAction) {
            self.onImage = onImage
            self.dismiss = dismiss
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage {
                onImage(image)
            }
            dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            dismiss()
        }
    }
}

// MARK: - Local mark

/// Two-layer rounded-rectangle Sill mark for the empty state. The shared
/// `SillMark` view is not used here.
private struct SillChatMarkView: View {
    @Environment(\.theme) private var theme

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(theme.text)
                .frame(width: 26, height: 26)
            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                .fill(theme.background)
                .frame(width: 10, height: 10)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Previews

#Preview("Create chat, empty") {
    NavigationStack {
        SillChatScreen(
            session: SillChatSession(choice: .all, prompt: nil, testOptions: SillUITestOptions()),
            onPreview: {},
            onSave: {}
        )
    }
}

#Preview("Edit chat, built") {
    if let design = ExampleLibrary.design(kind: .mountTam) {
        NavigationStack {
            SillChatScreen(
                session: SillChatSession(
                    widget: SavedWidget(id: "preview-mount-tam", name: design.name, designJSON: "{}", updatedAt: .now),
                    design: design,
                    size: .medium,
                    testOptions: SillUITestOptions()
                ),
                onPreview: {},
                onSave: {}
            )
        }
    }
}
