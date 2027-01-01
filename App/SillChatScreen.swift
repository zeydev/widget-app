import AccountKit
import DesignKit
import PhotosUI
import SharedStore
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import WidgetCore

/// Creation, revisions and onboarding share the same conversation and composer.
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
    var isOnboarding: Bool = false
    var onboardingNote: String? = nil
    @State private var showingUsage = false
    @State private var stepsExpanded = false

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
    @State private var showPhotoPicker = false
    @State private var photoItem: PhotosPickerItem?
    @State private var showCameraPicker = false
    @State private var cameraUnavailable = false
    @State private var showFileImporter = false

    private static let bottomAnchorID = "sill-chat-bottom"

    static let createStarters = [
        ("My schedule today", "calendar"),
        ("My steps today", "figure.walk"),
        ("Today's weather", "cloud.sun"),
        ("Countdown to my birthday", "birthday.cake"),
        ("A minimalist digital clock", "clock"),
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

    private var fillColor: Color { SillTheme().chatFill }
    private var placeholderColor: Color { SillTheme().chatPlaceholder }
    private var canvasBackground: Color { theme.background }
    private var exhausted: Bool { session.allowanceStatus?.isAtLimit == true && !session.isGenerating }

    private var trimmedPrompt: String {
        session.prompt.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSend: Bool {
        (!exhausted || (session.canUndo && WidgetChatState.isUndo(trimmedPrompt)))
            && (!trimmedPrompt.isEmpty || session.attachment != nil) && !session.isGenerating && !session.isPhotoLoading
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

    private var suggestions: [(String, String)] {
        session.showsStarters && isEmptyState && !exhausted && !session.hasUnsent && session.prompt.isEmpty ? Self.createStarters : []
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            chatContent
            composerArea
        }
        .background(canvasBackground.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            session.recordChatOpening()
            session.preview(nil)
            session.refreshAllowance()
        }
        // The preview is still sliding away when the chat appears. A keyboard
        // that opens during that slide covers the composer and stays there.
        .task {
            guard session.focusSizeRequest else { return }
            do { try await Task.sleep(for: .milliseconds(700)) } catch { return }
            session.focusSizeRequest = false
            composerFocused = true
        }
        // UTC midnight and local midnight can be hours apart. A fresh
        // status schedules the next reset, even if the chat stays open.
        .task(id: session.allowanceStatus?.resetsAt) {
            guard let reset = session.allowanceStatus?.resetsAt else { return }
            do {
                try await Task.sleep(for: .seconds(max(1, reset.timeIntervalSinceNow + 1)))
            } catch { return }
            session.refreshAllowance()
        }
        .sheet(isPresented: $showingUsage) {
            if let status = session.allowanceStatus {
                ScrollView { SillUsageCard(status: status).padding(20) }
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
        }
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
            // Cleared at once, so picking the same photo again works too.
            photoItem = nil
            session.loadPhoto(name: "Photo") {
                guard let data = try await item.loadTransferable(type: Data.self), !data.isEmpty else {
                    throw CocoaError(.fileReadUnknown)
                }
                // The expensive part, so never on the main actor.
                return await Task.detached(priority: .userInitiated) {
                    PhotoEncoding.downsampledJPEG(from: data)
                }.value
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
                adoptJPEG(name: name, allowsNameOnly: true) {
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
        .alert("Sill makes Home Screen widgets only", isPresented: $session.showsHomeScreenOnly) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Update your request to describe a Home Screen widget.")
        }
        .alert("Replace what you typed?", isPresented: $session.isAskingToReplace) {
            Button("Replace", role: .destructive) {
                session.editFailedPrompt(replacing: true)
                DispatchQueue.main.async { composerFocused = true }
            }
            Button("Keep what I typed", role: .cancel) {}
        } message: {
            Text("Editing the earlier sentence removes the message or photo you haven't sent.")
        }
        .alert("Send with your earlier photo?", isPresented: $session.isAskingToSendEarlierPhoto) {
            Button("Send earlier photo") { session.sendComposer(withEarlierPhoto: true) }
            Button("Not yet", role: .cancel) {}
        } message: {
            Text("The new photo couldn't be added, so the earlier one is still attached.")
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
                        .padding(.horizontal, isOnboarding ? 102 : 76)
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
                .accessibilityAddTraits(.isHeader)
            if !isOnboarding, session.design != nil, !session.isGenerating {
                if session.availableSizes.count > 1 {
                    Menu {
                        Picker("Showing", selection: $session.size) {
                            ForEach(session.availableSizes, id: \.self) { size in
                                Text(size.title).tag(size)
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(session.size.title)
                            Image(systemName: "chevron.down").font(.caption2)
                        }
                        .font(theme.body(size: 13))
                        .foregroundStyle(theme.textMuted)
                        .padding(.vertical, 14)
                        .contentShape(Rectangle())
                        .padding(.vertical, -14)
                    }
                    .accessibilityLabel("Showing \(session.size.title)")
                } else {
                    Text(session.size.title)
                        .font(theme.body(size: 13))
                        .foregroundStyle(theme.textMuted)
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var headerButtons: some View {
        HStack(spacing: 12) {
            if !isOnboarding || !session.canSave || session.isSaved {
                SillRoundButton(
                    symbol: "chevron.left",
                    label: session.isEditing || isOnboarding ? "Back" : "Close",
                    action: exitScreen
                )
            }
            Spacer(minLength: 0)
            if session.canSave {
                Button(action: onSave) {
                    Text(isOnboarding ? "Continue" : "Save")
                        .font(theme.body(size: 15).weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 40)
                        .background(SillTheme().actionFill, in: Capsule())
                        .frame(minHeight: 44)
                        .contentShape(Capsule())
                }
                .buttonStyle(PressButtonStyle())
                .accessibilityLabel(isOnboarding ? "Continue" : "Save widget")
                .accessibilityIdentifier(isOnboarding ? "preview-chat-widget" : "save-chat-widget")
            } else if isEmptyState {
                Text(session.requestedSizeLabel)
                    .font(theme.body(size: 15).weight(.medium))
                    .foregroundStyle(theme.textMuted)
                    .padding(.trailing, 6)
            }
        }
    }

    // MARK: Transcript

    private var chatContent: some View {
        GeometryReader { proxy in
            ScrollViewReader { scrollProxy in
                ScrollView {
                    transcript(proxyHeight: proxy.size.height)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .simultaneousGesture(TapGesture().onEnded {
                    composerFocused = false
                    showAttachMenu = false
                })
                .onAppear {
                    if !session.turns.isEmpty {
                        scrollProxy.scrollTo(Self.bottomAnchorID, anchor: .bottom)
                    }
                }
                .onChange(of: proxy.size.height) { old, height in
                    if height < old && composerFocused && !isEmptyState {
                        scrollProxy.scrollTo(Self.bottomAnchorID, anchor: .bottom)
                    }
                }
                .onChange(of: session.allowanceBlockMessage) { _, message in
                    if message != nil && !session.isGenerating { scrollToBottom(scrollProxy) }
                }
                .onChange(of: session.turns.last?.id) { _, _ in scrollToBottom(scrollProxy) }
                .onChange(of: session.isGenerating) { _, _ in
                    stepsExpanded = false
                    scrollToBottom(scrollProxy)
                }
                .onChange(of: session.steps.count) { _, _ in
                    if stepsExpanded { scrollToBottom(scrollProxy) }
                }
                .onChange(of: session.errorMessage) { _, _ in scrollToBottom(scrollProxy) }
                .onChange(of: session.size) { _, _ in scrollToBottom(scrollProxy) }
            }
        }
    }

    private func transcript(proxyHeight: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            if isEmptyState {
                emptyHero
                    .padding(.top, textSize.isAccessibilitySize ? 8 : max(0, proxyHeight * 0.34 - 62))
                if textSize.isAccessibilitySize && !suggestions.isEmpty {
                    suggestionsRow
                }
            }

            if let initial = session.startingRevision {
                revisionTile(initial)
            }

            ForEach(session.turns) { turn in
                turnView(turn)
                if let revision = session.revisions[turn.id] {
                    revisionTile(revision)
                }
            }

            if session.isGenerating {
                buildingCard
            } else if let design = session.design, !currentAlreadyShown {
                buildCard(design: design)
                if let onboardingNote, session.question == nil, session.errorMessage == nil {
                    Text(onboardingNote).font(theme.body(size: 17)).foregroundStyle(theme.text)
                }
            }

            if let design = session.design, !session.isGenerating, session.question == nil {
                SillAccessCard(bindings: design.bindings) { session.reloadLive() }
            }
            if !session.isGenerating, !session.steps.isEmpty {
                buildSteps
            }
            if let message = session.errorMessage { errorCard(message) }
            if !session.isGenerating { usageNotice }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(minHeight: proxyHeight, alignment: .top)
        .contentShape(Rectangle())
        .background {
            if isEmptyState {
                SillPearlGlow(placement: .chat)
                    .opacity(composerFocused ? 0 : 1)
                    .animation(Motion.out(0.28, reduceMotion: reduceMotion), value: composerFocused)
            }
        }
        .id(Self.bottomAnchorID)
    }

    private var currentAlreadyShown: Bool {
        if let id = session.latestDesignTurn { return session.revisions[id] != nil }
        return session.startingRevision != nil
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        withAnimation(Motion.inOut(Motion.Duration.standard, reduceMotion: reduceMotion)) {
            proxy.scrollTo(Self.bottomAnchorID, anchor: .bottom)
        }
    }

    // MARK: Empty state

    private var emptyHero: some View {
        VStack(spacing: 16) {
            Image("SillLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 90, height: 52)
                .accessibilityHidden(true)
            Text(textSize.isAccessibilitySize ? "What do you want on your Home Screen?" : "What do you want on\nyour Home Screen?")
                .font(textSize.isAccessibilitySize ? theme.body(size: 17).bold() : theme.display(size: 29))
                .tracking(-1)
                .foregroundStyle(theme.text)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
    }

    // MARK: Turns

    private func turnView(_ turn: WidgetChatTurn) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if turn.isConnectionConfirmation == true {
                Label(turn.prompt, systemImage: "checkmark.circle.fill")
                    .font(theme.body(size: 15).weight(.medium))
                    .foregroundStyle(theme.textMuted)
            } else {
                HStack(alignment: .top, spacing: 0) {
                    Spacer(minLength: textSize.isAccessibilitySize ? 12 : 48)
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
                            .lineLimit(nil)
                            .fixedSize(horizontal: false, vertical: true)
                            .foregroundStyle(theme.text)
                            .lineSpacing(2)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 13)
                            .background(fillColor, in: UnevenRoundedRectangle(
                                topLeadingRadius: 22, bottomLeadingRadius: 22,
                                bottomTrailingRadius: 6, topTrailingRadius: 22
                            ))
                    }
                }
            }

            if turn.id == session.turns.last?.id, let id = session.question?.connectorID {
                SillConnectCard(connectorID: id, account: account) { answer, connected in
                    guard session.turns.last?.id == turn.id, session.question?.connectorID == id else { return }
                    composerFocused = false
                    session.sendTapped(answer, connectionConfirmed: connected)
                }
                .id(turn.id)
                .disabled(exhausted)
            } else if let reply = turn.reply, !reply.isEmpty {
                Text(reply)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, session.turns.count == 1 ? 14 : 4)
                    .font(theme.body(size: 17))
                    .foregroundStyle(theme.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if turn.id == session.turns.last?.id, let question = session.question, question.connectorID == nil, !question.options.isEmpty {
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
                    session.sendTapped(option)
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
                .disabled(exhausted)
                .accessibilityHint("Sends this answer.")
            }
        }
        .padding(.top, 2)
    }

    // MARK: Widget replies

    private func revisionTile(_ revision: SillChatSession.Revision) -> some View {
        let isCurrent = !session.isGenerating && revision.turnID == session.latestDesignTurn
        let live = session.shownLive(for: revision)
        return Group {
            if isCurrent {
                buildCard(design: revision.design)
            } else {
                Button {
                    session.preview(revision)
                    onPreview()
                } label: {
                    SillWidgetTile(
                        design: revision.design, size: revision.size, appearance: widgetAppearance,
                        weather: live.weather, health: live.health,
                        web: live.web, phone: live.phone ?? PhoneValues()
                    )
                    .frame(maxWidth: tileWidth(revision.size))
                    .shadow(color: .black.opacity(0.08), radius: 5, y: 3)
                }
                .buttonStyle(PressButtonStyle())
                .disabled(session.isGenerating)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Preview earlier version, \(revision.design.name), \(revision.size.title)")
                .accessibilityHint("Open to review or save this version.")
                .accessibilityIdentifier("preview-earlier-widget")
            }
        }
    }

    private func tileWidth(_ size: WidgetSize) -> CGFloat {
        size == .small ? 165 : min(size.tileWidth, 440)
    }

    private func buildCard(design: WidgetDesign) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onPreview) {
                SillWidgetTile(
                    design: design, size: session.size, appearance: widgetAppearance,
                    weather: session.shownWeather, health: session.shownHealth, web: session.shownWeb,
                    phone: session.phoneValues, state: session.shownState
                )
                .frame(maxWidth: tileWidth(session.size))
                .shadow(color: .black.opacity(0.08), radius: 5, y: 3)
            }
            .buttonStyle(PressButtonStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Open preview, \(design.name), \(session.size.title)")
            .accessibilityIdentifier("open-preview")
            .contextMenu {
                appearanceToggle
                if !session.hasUnsent, session.question == nil, session.errorMessage == nil {
                    ForEach(["Make it simpler", "Make the text bigger", "Try different colors"], id: \.self) { edit in
                        Button(edit) {
                            session.prompt = edit
                            composerFocused = true
                        }
                    }
                }
                if session.canUndo {
                    Button("Undo last change", systemImage: "arrow.uturn.backward") {
                        session.sendTapped("Undo that")
                    }
                }
            }
            if !isOnboarding && session.revisions.isEmpty {
                Button(action: onPreview) {
                    HStack(spacing: 8) {
                        Text("Preview & sizes").font(theme.body(size: 14).weight(.medium))
                        Image(systemName: "chevron.right").font(.caption2)
                    }
                    .foregroundStyle(theme.textMuted)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            exampleNote(design)
        }
    }

    private var appearanceToggle: some View {
        let isDark = (widgetAppearance ?? systemAppearance) == .dark
        return Button(
            isDark ? "Show widget in light mode" : "Show widget in dark mode",
            systemImage: isDark ? "sun.max" : "moon"
        ) {
            widgetAppearance = isDark ? .light : .dark
        }
        .accessibilityIdentifier("widget-appearance")
    }

    /// Without live weather the renderer draws example weather. Say so.
    @ViewBuilder private func exampleNote(_ design: WidgetDesign) -> some View {
        if design.bindings?.weather != nil, session.shownWeather == nil {
            Text(session.isLoadingLive ? "Loading live weather" : "Example weather. The live weather could not load.")
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
                .padding(.top, 8)
        }
        // Allowed, but nothing there: dashes alone look like a fault.
        if design.bindings?.music != nil, !session.isLoadingLive, !session.isGenerating,
           let music = session.phoneValues.music, music.status == "ok", music.items.isEmpty {
            Text("Apple Music has no recent songs on this iPhone. Sill can't see what you play in Spotify or other apps.")
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
                .padding(.top, 8)
        }
    }

    private var buildSteps: some View {
        let title = session.isGenerating ? "Working" : "Build steps"
        return VStack(alignment: .leading, spacing: 10) {
            let label = HStack(spacing: 10) {
                if session.isGenerating { SillWorkingMark(start: session.buildStarted ?? .now) }
                Text(title).font(theme.body(size: session.isGenerating ? 16 : 14).weight(.medium))
                if !session.steps.isEmpty {
                    Image(systemName: stepsExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption)
                }
            }
            .foregroundStyle(theme.textMuted)
            .frame(minHeight: 44)
            .contentShape(Rectangle())

            if session.steps.isEmpty {
                label
            } else {
                Button {
                    withAnimation(Motion.out(Motion.Duration.fast, reduceMotion: reduceMotion)) {
                        stepsExpanded.toggle()
                    }
                } label: { label }
                .buttonStyle(.plain)
                .accessibilityLabel(title)
                .accessibilityValue(stepsExpanded ? "Expanded" : "Collapsed")
                .accessibilityIdentifier("build-steps")
            }
            if stepsExpanded {
                ForEach(session.steps) { step in
                    Label {
                        Text(step.label)
                    } icon: {
                        Image(systemName: step.status == .running ? "clock" :
                            (step.status == .done ? "checkmark" : "minus"))
                            .foregroundStyle(step.status == .done ? theme.positive : theme.textMuted)
                    }
                    .font(theme.body(size: 15))
                    .foregroundStyle(theme.textMuted)
                    .accessibilityValue(step.status == .running ? "In progress" :
                        (step.status == .done ? "Done" : "No result"))
                }
            }
        }
    }

    private var buildingCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            buildSteps
            Group {
                if session.hasPartialDesign, let design = session.design,
                   design.layout(for: session.size) != nil {
                    SillWidgetTile(
                        design: design, size: session.size, appearance: widgetAppearance,
                        weather: session.shownWeather, health: session.shownHealth,
                        web: session.shownWeb, phone: session.phoneValues, state: session.shownState
                    )
                    .allowsHitTesting(false)
                } else {
                    SillChatPlaceholder(size: session.size, start: session.buildStarted ?? .now)
                }
            }
                .frame(maxWidth: tileWidth(session.size))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(session.latestDesignTurn == nil ? "Building your widget" : "Updating your widget")
                .accessibilityIdentifier("generation-loading")
        }
    }

    private func errorCard(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(message)
                .font(theme.body(size: 17))
                .lineSpacing(3)
                .foregroundStyle(theme.text)
                .accessibilityIdentifier("generation-error")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { recoveryActions }
                    .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 8) { recoveryActions }
            }
        }
    }

    @ViewBuilder private var recoveryActions: some View {
        Button { session.retry() } label: {
            Label("Try again", systemImage: "arrow.counterclockwise")
                .font(theme.body(size: 15).weight(.semibold))
                .foregroundStyle(SillTheme().pearlLabel)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(SillTheme().pearlSelection, in: Capsule())
        }
        .buttonStyle(PressButtonStyle())
        .disabled(exhausted)
        .accessibilityIdentifier("retry-generation")

        Button {
            session.editFailedPrompt()
            if !session.isAskingToReplace { DispatchQueue.main.async { composerFocused = true } }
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
            if !textSize.isAccessibilitySize && !suggestions.isEmpty {
                suggestionsRow
                    .transition(.opacity)
            }
            if session.isPhotoLoading {
                photoLoadingChip
                    .transition(.opacity)
            } else if let attachment = session.attachment {
                attachmentChip(attachment.name)
                    .transition(.opacity)
            }
            if let problem = session.photoProblem {
                Text(problem).font(theme.body(size: 13)).foregroundStyle(theme.warning)
                    .accessibilityIdentifier("photo-error")
                    .padding(.horizontal, 16)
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
            value: session.attachment != nil
        )
        .animation(
            Motion.inOut(Motion.Duration.fast, reduceMotion: reduceMotion),
            value: session.isPhotoLoading
        )
        .animation(
            Motion.inOut(Motion.Duration.fast, reduceMotion: reduceMotion),
            value: showAttachMenu
        )
    }

    @ViewBuilder private var usageNotice: some View {
        if let notice = session.allowanceBlockMessage ?? session.allowanceWarningText {
            VStack(alignment: .leading, spacing: 8) {
                Divider().padding(.bottom, 8)
                if exhausted, let status = session.allowanceStatus {
                    Text(status.committed >= status.limit ? "Monthly limit reached" : "Builds and changes in progress")
                        .font(theme.body(size: 16).weight(.semibold))
                        .foregroundStyle(theme.text)
                        .accessibilityIdentifier("allowance-blocked")
                    if status.committed >= status.limit {
                        Text("Your builds and changes reset on \(status.resetDateText).")
                            .foregroundStyle(theme.textMuted)
                    } else {
                        Text("Your remaining builds and changes are in use. Check back when they finish.")
                            .foregroundStyle(theme.textMuted)
                    }
                    if session.canSave {
                        Text("You can still preview and save your widget.")
                            .foregroundStyle(theme.textMuted)
                    }
                } else {
                    Text(notice).foregroundStyle(theme.textMuted)
                        .accessibilityIdentifier(session.allowanceBlockMessage == nil
                            ? "allowance-warning" : "allowance-blocked")
                        .onAppear { if session.allowanceBlockMessage == nil { session.markWarningSeen() } }
                }
                if session.allowanceStatus != nil {
                    Button { showingUsage = true } label: {
                        HStack(spacing: 6) {
                            Text("View usage")
                            Image(systemName: "chevron.right").font(.caption2)
                        }
                        .fontWeight(.medium)
                        .foregroundStyle(SillTheme().pearlLabel)
                        .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("chat-view-usage")
                }
            }
            .font(theme.body(size: 15))
        }
    }

    /// Runs a downsample off the main actor. It always runs, even after a newer
    /// pick, because the file importer's access ends inside it.
    private func adoptJPEG(
        name: String, allowsNameOnly: Bool = false, downsample: @escaping @Sendable () -> Data?
    ) {
        session.loadPhoto(name: name, allowsNameOnly: allowsNameOnly) {
            await Task.detached(priority: .userInitiated) { downsample() }.value
        }
    }

    /// Shown instead of the photo it replaces. Cancelling brings that one back.
    private var photoLoadingChip: some View {
        HStack(spacing: 8) {
            ProgressView()
                .accessibilityHidden(true)
            Text("Adding photo")
                .font(theme.body(size: 15).weight(.medium))
                .foregroundStyle(theme.text)
                .lineLimit(1)
                .accessibilityIdentifier("photo-loading")
            chipRemoveButton("Cancel adding photo") { session.cancelPhotoLoad() }
                .accessibilityIdentifier("cancel-photo")
        }
        .padding(.leading, 14)
        .padding(.trailing, 2)
        .background(fillColor, in: Capsule())
        .padding(.horizontal, 16)
    }

    private func chipRemoveButton(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(theme.textMuted)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressButtonStyle())
        .accessibilityLabel(label)
    }

    private func attachmentChip(_ name: String) -> some View {
        HStack(spacing: 8) {
            if let thumbnail = session.attachmentThumbnail {
                Image(uiImage: thumbnail)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 28, height: 28)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .accessibilityLabel("Attached photo")
                    .accessibilityIdentifier("attachment-thumbnail")
            } else {
                Image(systemName: "paperclip")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(theme.textMuted)
            }
            Text(name)
                .font(theme.body(size: 15).weight(.medium))
                .foregroundStyle(theme.text)
                .lineLimit(1)
            chipRemoveButton("Remove attachment") { session.removeAttachment() }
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
                ForEach(suggestions, id: \.0) { suggestion, symbol in
                    Button {
                        session.prompt = suggestion
                        composerFocused = true
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: symbol).foregroundStyle(theme.accent).accessibilityHidden(true)
                            Text(suggestion).font(theme.body(size: 15).weight(.medium))
                        }
                        .foregroundStyle(theme.textMuted)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .overlay { Capsule().strokeBorder(theme.rule, lineWidth: 1) }
                        .contentShape(Capsule())
                    }
                    .buttonStyle(PressButtonStyle())
                    .accessibilityLabel(suggestion)
                    .accessibilityHint("Fills the message box. Nothing is sent yet.")
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .padding(.horizontal, 16)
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
            attachRow(symbol: "photo", title: "Photos") { openPhotos() }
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

    private func openPhotos() {
        if session.spoilsSecondPhotoForTests {
            let isFirst = session.attachment == nil
            let bounds = CGRect(x: 0, y: 0, width: 40, height: 40)
            let sample = UIGraphicsImageRenderer(bounds: bounds).jpegData(withCompressionQuality: 0.8) { context in
                UIColor.orange.setFill()
                context.fill(bounds)
            }
            session.loadPhoto(name: "Photo") { isFirst ? sample : nil }
            return
        }
        guard session.holdsPhotoForTests else {
            showPhotoPicker = true
            return
        }
        session.loadPhoto(name: "Photo") {
            try await Task.sleep(for: .seconds(3600))
            return nil
        }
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
        if exhausted {
            composerField
        } else if textSize.isAccessibilitySize {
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
        Button(action: toggleAttachMenu) {
            Image(systemName: showAttachMenu ? "xmark" : "plus")
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(theme.text)
                .frame(width: 50, height: 50)
                .sillGlass(in: Circle(), interactive: true)
        }
        .buttonStyle(PressButtonStyle())
        .accessibilityLabel(showAttachMenu ? "Close attachments" : "Attach a photo or file")
        .accessibilityIdentifier("composer-plus")
    }

    private var composerField: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField(
                placeholderText, text: $session.prompt,
                prompt: Text(textSize.isAccessibilitySize ? "Message" : placeholderText).foregroundStyle(placeholderColor),
                axis: .vertical
            )
                .focused($composerFocused)
                .font(theme.body(size: 17))
                .foregroundStyle(theme.text)
                .lineLimit(1...(textSize.isAccessibilitySize ? 2 : 5))
                .padding(.leading, 16)
                .padding(.vertical, 14)
                .frame(minHeight: 50)
                .accessibilityLabel(placeholderText)
                .accessibilityIdentifier("widget-prompt")

            trailingButton
                .padding(.trailing, 3)
                .padding(.bottom, 3)
        }
        .sillGlass(in: RoundedRectangle(cornerRadius: 25, style: .continuous))
    }

    @ViewBuilder private var trailingButton: some View {
        if session.isGenerating {
            Button { session.stop() } label: {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(theme.background)
                    .frame(width: 14, height: 14)
                    .frame(width: 38, height: 38)
                    .background(theme.text, in: Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressButtonStyle())
            .accessibilityLabel("Stop generating")
        } else if trimmedPrompt.isEmpty && session.attachment == nil && !exhausted {
            // Typing only. No mic button: dictation comes from the native
            // iOS keyboard when it is up. The clear slot keeps the field
            // trailing padding stable.
            Color.clear
                .frame(width: 38, height: 38)
                .frame(width: 44, height: 44)
                .accessibilityHidden(true)
        } else {
            Button {
                composerFocused = false
                showAttachMenu = false
                // Sending consumes the chip.
                session.sendComposer()
            } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Color.white)
                    .frame(width: 38, height: 38)
                    .background(canSend ? SillTheme().actionFill : theme.textMuted, in: Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressButtonStyle())
            .disabled(!canSend)
            .opacity(canSend ? 1 : 0.35)
            .accessibilityLabel("Send prompt")
            .accessibilityHint(session.isPhotoLoading ? "Available once the photo is added." : "")
            .accessibilityIdentifier("send-prompt")
        }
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
