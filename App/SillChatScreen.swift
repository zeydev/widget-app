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
    @State private var pendingSizePrompt: String?
    /// Light or dark for the widget only. Nil follows the phone.
    @State private var widgetAppearance: ColorScheme?

    // Attach flow. The plus button toggles a menu with Camera,
    // Photos, and Files. A picked item becomes a chip above the composer;
    // sending with a chip and no typed prompt uses the chip as the prompt
    // until real image input lands. There is no mic button: dictation
    // comes from the native iOS keyboard.
    @State private var showAttachMenu = false
    @State private var fieldClearsMenu = false
    @State private var showPhotoPicker = false
    @State private var photoItem: PhotosPickerItem?
    @State private var showCameraPicker = false
    @State private var cameraUnavailable = false
    @State private var showFileImporter = false

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @AccessibilityFocusState private var plusFocused: Bool
    @State private var watchedAttempt: UUID?
    @State private var acknowledgedAttempt: UUID?
    @State private var firstArtworkAttempt: UUID?
    @State private var heldPhase: BuildPhase?
    @State private var openedTranscript = false
    @State private var nearBottom = true
    @State private var answerBelow = false
    @State private var answerAtTop = false
    @State private var focusedJumpTarget: String?
    @State private var markVisible = false
    @State private var scrolling = false
    private enum TilePosition: Equatable { case above, visible, below }
    @State private var tilePosition: TilePosition = .above

    private static let tileID = "sill-chat-tile"
    private static let answerID = "sill-chat-answer"
    private static let bottomAnchorID = "sill-chat-bottom"

    private var presentingAttachmentPicker: Bool {
        showPhotoPicker || showFileImporter || showCameraPicker || cameraUnavailable
    }

    private var attaching: Bool { showAttachMenu || presentingAttachmentPicker }

    private var chatVisible: Bool {
        scenePhase == .active && !showingUsage && !presentingAttachmentPicker
            && !session.isAskingToSendEarlierPhoto && !session.isAskingToReplace && !session.showsHomeScreenOnly
    }

    private var active: Bool { chatVisible && !showAttachMenu }

    // The inline menu leaves a finished answer in place, but interrupts
    // observation of a running build just like a picker does.
    private var canShowBuild: Bool {
        chatVisible && (!showAttachMenu || session.presentation?.committedAt != nil)
    }

    private struct TranscriptEvent: Equatable {
        let turn: UUID?
        let building: Bool
        let attempt: UUID?
        let error: String?
        let block: String?
    }

    private var transcriptEvent: TranscriptEvent {
        TranscriptEvent(turn: session.turns.last?.id, building: session.isGenerating,
                        attempt: session.presentation?.attempt, error: session.errorMessage,
                        block: session.allowanceBlockMessage)
    }

    private static let createStarters = [
        "Mount Tam at sunrise", "The moon tonight", "Bitcoin price right now", "My steps today",
    ]

    private var titleText: String {
        if let design = session.chatDesign, !design.name.isEmpty { return design.name }
        if let titleWhenEmpty, !titleWhenEmpty.isEmpty { return titleWhenEmpty }
        if session.chatDesign == nil { return "New widget" }
        return session.isEditing ? "Edit widget" : "New widget"
    }

    private func exitScreen() {
        if session.isGenerating { watchedAttempt = nil }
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
        if session.isEditing || session.chatDesign != nil || session.isGenerating {
            return "Describe a change"
        }
        return "Describe a widget"
    }

    private var isEmptyState: Bool {
        session.turns.isEmpty
            && session.chatDesign == nil
            && !session.isGenerating
            && session.errorMessage == nil
    }

    private var suggestions: [String] {
        isEmptyState && !exhausted && !session.hasUnsent && session.prompt.isEmpty ? Self.createStarters : []
    }

    private var mayFocusSizePrompt: Bool {
        active && !composerFocused && !scrolling && !exhausted && !session.isGenerating
            && !session.isPhotoLoading && session.attachment == nil && session.question == nil
            && session.prompt == pendingSizePrompt
    }

    var body: some View {
        ScrollViewReader { scrollProxy in
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    headerBar(scrollProxy)
                        // Swap only the covered controls, without a transition.
                        .animation(nil, value: showAttachMenu)
                        .accessibilityElement(children: showAttachMenu ? .ignore : .contain)
                        .accessibilityHidden(showAttachMenu)
                    chatContent(scrollProxy)
                }
                .allowsHitTesting(!showAttachMenu)
                .accessibilityHidden(showAttachMenu)
                .overlay {
                    // Consume the tap before it can save, navigate or open a
                    // preview. The composer and its menu stay interactive.
                    if showAttachMenu {
                        Button { showAttachMenu = false } label: {
                            Color.clear.contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHidden(true)
                        .transition(.identity)
                    }
                }
                composerArea
            }
        }
        .background(canvasBackground.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            // The native stack can reveal the chat during a cancelled Back.
            // Its path clears the older selection only on a completed pop.
            if isOnboarding { session.preview(nil) }
            session.refreshAllowance()
            // Consume the one-shot intent even if this return is interrupted.
            if session.focusSizeRequest {
                session.focusSizeRequest = false
                pendingSizePrompt = session.prompt
            }
        }
        .background {
            if pendingSizePrompt != nil {
                SillPresentationObserver { presented in
                    defer { pendingSizePrompt = nil }
                    if presented && mayFocusSizePrompt { composerFocused = true }
                }
                .onChange(of: mayFocusSizePrompt, initial: true) { _, allowed in
                    if !allowed { pendingSizePrompt = nil }
                }
            }
        }
        .onDisappear { pendingSizePrompt = nil }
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
        .onChange(of: exhausted) { _, blocked in
            if blocked { showAttachMenu = false }
        }
        .onChange(of: composerFocused) { _, focused in
            if focused { showAttachMenu = false }
            else { focusedJumpTarget = nil }
        }
    }

    // MARK: Toolbar

    private func headerBar(_ scrollProxy: ScrollViewProxy) -> some View {
        Group {
            if textSize.isAccessibilitySize {
                VStack(spacing: 6) {
                    headerButtons(scrollProxy)
                    headerTitle
                        .padding(.horizontal, 8)
                }
            } else {
                ZStack {
                    headerTitle
                        // Two 44pt targets, a 4pt gap and 4pt clear of the title.
                        .padding(.horizontal, isOnboarding ? 102 : (session.turns.isEmpty ? 76 : 96))
                    headerButtons(scrollProxy)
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
            if !isOnboarding, session.isGenerating {
                // The size subtitle replaces this space at commit.
                Text((session.presentation?.size ?? session.chatSize).title)
                    .font(theme.body(size: 13)).hidden()
            } else if !isOnboarding, session.chatDesign != nil {
                if session.availableSizes.count > 1 {
                    if showAttachMenu {
                        sizeMenuLabel.accessibilityHidden(true)
                    } else {
                        Menu {
                            Picker("Showing", selection: $session.chatSize) {
                                ForEach(session.availableSizes, id: \.self) { size in
                                    Text(size.title).tag(size)
                                }
                            }
                        } label: {
                            sizeMenuLabel
                        }
                        .accessibilityLabel("Showing \(session.chatSize.title)")
                    }
                } else {
                    Text(session.chatSize.title)
                        .font(theme.body(size: 13))
                        .foregroundStyle(theme.textMuted)
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var sizeMenuLabel: some View {
        HStack(spacing: 4) {
            Text(session.chatSize.title)
            Image(systemName: "chevron.down").font(.caption2)
        }
        .font(theme.body(size: 13))
        .foregroundStyle(theme.textMuted)
        .padding(.vertical, 14)
        .contentShape(Rectangle())
        .padding(.vertical, -14)
    }

    // Glass buttons can remain accessible through a hidden parent on iOS 27.
    private func coveredHeaderIcon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 19, weight: .semibold))
            .frame(width: 44, height: 44)
            .foregroundStyle(theme.text)
            .sillGlass(in: Circle())
            .accessibilityHidden(true)
    }

    private func headerButtons(_ scrollProxy: ScrollViewProxy) -> some View {
        // Each button supplies its own glass. A shared glass container gives
        // Close the entire row's accessibility frame on iOS 27.
        HStack(spacing: 12) {
            HStack(spacing: 4) {
                if !isOnboarding || !session.chatCanSave || session.isSaved {
                    if showAttachMenu {
                        coveredHeaderIcon("chevron.left")
                    } else {
                        SillRoundButton(
                            symbol: "chevron.left",
                            label: session.isEditing || isOnboarding ? "Back" : "Close",
                            action: exitScreen
                        )
                        .contentShape(.accessibility, Circle())
                    }
                }
                if chatVisible && !session.turns.isEmpty && (answerBelow || tilePosition == .below) {
                    if showAttachMenu {
                        coveredHeaderIcon("arrow.down.to.line")
                    } else {
                        SillRoundButton(symbol: "arrow.down.to.line", label: "Jump to latest answer") {
                            // Keep the answer row beside its artwork even after a long disclosure.
                            // If even the folded row fills the viewport, a second Jump reaches the tile.
                            let showTile = answerAtTop && !stepsExpanded && tilePosition == .below
                            stepsExpanded = false
                            let target = showTile ? Self.tileID : Self.answerID
                            focusedJumpTarget = composerFocused ? target : nil
                            scrollProxy.scrollTo(target, anchor: .top)
                        }
                        .contentShape(.accessibility, Circle())
                        .transition(.identity)
                    }
                }
            }
            // Reserve the second target so scrolling never reflows the header.
            .frame(width: session.turns.isEmpty ? 44 : 92, alignment: .leading)
            Spacer(minLength: 0)
            if session.chatCanSave {
                let saveLabel = Text(isOnboarding ? "Continue" : "Save")
                    .font(theme.body(size: 15).weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 40)
                if showAttachMenu {
                    SillFloatingAction(action: nil) { saveLabel }
                } else {
                    SillFloatingAction(action: onSave) { saveLabel }
                        .accessibilityLabel(isOnboarding ? "Continue" : "Save widget")
                        .accessibilityIdentifier(isOnboarding ? "preview-chat-widget" : "save-chat-widget")
                }
            } else if session.isGenerating && textSize.isAccessibilitySize {
                Text(isOnboarding ? "Continue" : "Save")
                    .font(theme.body(size: 15).weight(.semibold))
                    .hidden()
            } else if isEmptyState {
                Text(session.requestedSizeLabel)
                    .font(theme.body(size: 15).weight(.medium))
                    .foregroundStyle(theme.textMuted)
                    .padding(.trailing, 6)
            }
        }
    }

    // MARK: Transcript

    private func chatContent(_ scrollProxy: ScrollViewProxy) -> some View {
        GeometryReader { proxy in
            ScrollView {
                transcript(proxyHeight: proxy.size.height)
            }
            .scrollIndicators(.hidden)
            .modifier(ChatScrollActivity(scrolling: $scrolling) { focusedJumpTarget = nil })
            .onChange(of: proxy.size.height) { oldHeight, height in
                // A keyboard change can briefly enlarge the viewport and clamp
                // the answer below the top. Restore Jump until the reader scrolls.
                guard height < oldHeight, composerFocused,
                      let target = focusedJumpTarget else { return }
                scrollProxy.scrollTo(target, anchor: .top)
            }
            .scrollDismissesKeyboard(.interactively)
            .simultaneousGesture(TapGesture().onEnded {
                dismissComposerKeyboard()
            })
            .onChange(of: transcriptEvent, initial: true) { old, event in
                follow(event, from: old, using: scrollProxy)
            }
            .onChange(of: canShowBuild) { _, visible in
                if !visible { watchedAttempt = nil }
            }
            .onDisappear { watchedAttempt = nil }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: acknowledgedAttempt)
    }

    private func follow(_ event: TranscriptEvent, from old: TranscriptEvent, using proxy: ScrollViewProxy) {
        let opening = !openedTranscript
        openedTranscript = true
        let sending = event.building && old.turn != event.turn
        if opening || (event.building && old.attempt != event.attempt) {
            watchedAttempt = active ? session.watchBuild() : nil
            stepsExpanded = false
        }
        guard active else {
            if old.building && !event.building { watchedAttempt = nil }
            return
        }

        if old.building && !event.building {
            // Only an attempt observed here can leave a receipt. Never
            // resurrect an offscreen completion when scrolling back to it.
            if !markVisible || tilePosition != .visible || event.turn != old.turn {
                watchedAttempt = nil
            }
            // A watched success gets one tap. Scrolling back and reopening never retrigger it.
            if old.attempt == event.attempt, !scrolling, !stepsExpanded, resultTitle != nil {
                acknowledgedAttempt = event.attempt
            }
            if voiceOver, watchedAttempt != nil {
                if let resultTitle {
                    AccessibilityNotification.Announcement("Widget \(resultTitle.lowercased()).").post()
                } else if event.error != nil {
                    AccessibilityNotification.Announcement("Build stopped. Your sentence is kept.").post()
                } else if session.question != nil {
                    AccessibilityNotification.Announcement("Sill has a question.").post()
                }
            }
            if resultTitle == nil { watchedAttempt = nil }
        }
        guard opening || sending || (nearBottom && !stepsExpanded && !scrolling) else { return }
        if event.block != nil && !event.building && event.block != old.block {
            proxy.scrollTo(Self.bottomAnchorID, anchor: .bottom)
        } else if event.turn != nil && (opening || sending) {
            proxy.scrollTo(Self.answerID, anchor: .top)
        } else if old.building && !event.building && event.turn == old.turn && answerBelow {
            proxy.scrollTo(Self.answerID, anchor: .top)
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

            if !isEmptyState {
                // Keep the first prompt's 18pt gap when its answer moves to
                // history. Later requests have 10pt of clearance on both sides.
                VStack(alignment: .leading, spacing: Self.answerGap) {
                    ForEach(session.turns) { turn in
                        turnView(turn)
                            .padding(.bottom, turn.id == session.turns.first?.id ? 8 : 0)
                        if let revision = session.revisions[turn.id] {
                            // Keep the same tile-to-reply gap when the answer moves into history.
                            VStack(alignment: .leading, spacing: Self.answerGap) {
                                revisionTile(revision)
                                if turn.id != session.turns.last?.id { reply(turn) }
                            }
                        } else if turn.id != session.turns.last?.id {
                            reply(turn)
                        }
                    }
                    latestAnswer(proxyHeight: proxyHeight)
                }
            }

            if let design = session.chatDesign, !session.isGenerating, session.question == nil {
                SillAccessCard(bindings: design.bindings) { session.reloadLive() }
                if session.missing != nil, let last = session.lastSentence {
                    SillConnectCard(prompt: last, account: account) {
                        guard session.prompt.isEmpty else { return }
                        session.prompt = last
                        session.send()
                    }
                }
            }
            if !session.isGenerating { usageNotice }
        }
        .padding(.horizontal, 20)
        .padding(.top, isEmptyState ? 20 : 16)
        // The composer already supplies the gap below the reserved line.
        .padding(.bottom, session.isGenerating ? 0 : 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Measure the turns at their natural height before filling the viewport.
        // Otherwise the stack can squeeze an aspect-fit history tile until the
        // new reply arrives and pushes the transcript past the viewport.
        .fixedSize(horizontal: false, vertical: true)
        .frame(minHeight: proxyHeight, alignment: .top)
        .contentShape(Rectangle())
        .background {
            if isEmptyState {
                SillPearlGlow(placement: .chat)
                    .opacity(composerFocused ? 0 : 1)
            }
        }
        .onGeometryChange(for: Bool.self) { geometry in
            geometry.frame(in: .scrollView).maxY <= proxyHeight + 64
        } action: { nearBottom = $0 }
        .id(Self.bottomAnchorID)
    }

    private static let answerGap: CGFloat = 10

    private func latestAnswer(proxyHeight: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: Self.answerGap) {
            // Stop removes the unfinished turn, but its progress can still
            // be in the session. Never attach those steps to the old reply.
            let hasSteps = !session.steps.isEmpty && (session.presentation == nil
                || session.presentation?.turn == session.turns.last?.id)
            if session.isGenerating || hasSteps || resultTitle != nil {
                buildSteps
            } else if canPreviewCurrent && !currentAlreadyShown {
                previewLink
            }
            if session.isGenerating || (session.chatDesign != nil && !currentAlreadyShown) {
                let artwork = session.chatDesign.flatMap { design in
                    !session.isGenerating || (session.hasPartialDesign && design.layout(for: answerSize) != nil)
                        ? design : nil
                }
                VStack(alignment: .leading, spacing: 0) {
                    if let design = artwork {
                        buildCard(design: design)
                    } else {
                        SillChatPlaceholder(size: answerSize)
                            .frame(maxWidth: tileWidth(answerSize))
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(loadingLabel)
                            .accessibilityIdentifier("generation-loading")
                    }
                }
                .background(alignment: .topLeading) {
                    // Stay mounted across placeholder -> artwork. Keep the same
                    // fit as the tile even when a weather note adds height.
                    if canAnimateAnswer, let build = session.presentation, !build.revision,
                       session.isGenerating || resultTitle != nil {
                        SillReadyPanes(size: answerSize, committedAt: session.isGenerating ? nil : build.committedAt)
                            .aspectRatio(CGFloat(answerSize.referenceWidth) / CGFloat(answerSize.referenceHeight),
                                         contentMode: .fit)
                            .frame(maxWidth: tileWidth(answerSize))
                            .id(build.attempt)
                            .transition(.identity)
                    }
                }
                .overlay {
                    if session.isGenerating, let build = session.presentation,
                       build.attempt == firstArtworkAttempt, build.attempt == watchedAttempt {
                        SillChatArrival(size: answerSize, drawable: artwork != nil,
                                        animate: canAnimateAnswer, revision: build.revision)
                            .id(build.attempt)
                            .transition(.identity)
                    }
                }
                .id(Self.tileID)
                .onGeometryChange(for: TilePosition.self) { geometry in
                    let frame = geometry.frame(in: .scrollView)
                    if frame.minY >= proxyHeight - 12 { return .below }
                    return frame.maxY <= 0 ? .above : .visible
                } action: { tilePosition = $0 }
                .onDisappear { tilePosition = .above }
            }
            if let last = session.turns.last { reply(last) }
            if let message = session.errorMessage { errorCard(message) }
            if !session.isGenerating, !currentAlreadyShown, session.chatDesign != nil,
               let onboardingNote, session.question == nil, session.errorMessage == nil {
                Text(onboardingNote).font(theme.body(size: 17)).foregroundStyle(theme.text)
            }
        }
        .id(Self.answerID)
        // Retry keeps the turn but starts a different attempt.
        .onChange(of: session.turns.last?.id, initial: true) { _, _ in
            focusedJumpTarget = nil
            firstArtworkAttempt = session.presentation?.attempt
        }
        .onGeometryChange(for: Bool.self) { geometry in
            geometry.frame(in: .scrollView).minY >= proxyHeight - 44
        } action: { answerBelow = $0 }
        .onGeometryChange(for: Bool.self) { geometry in
            geometry.frame(in: .scrollView).minY <= 1
        } action: { answerAtTop = $0 }
    }

    private var currentAlreadyShown: Bool {
        if let id = session.latestDesignTurn { return session.revisions[id] != nil }
        return session.startingRevision != nil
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
        .frame(maxWidth: .infinity, alignment: .leading)
        .id(turn.id)
    }

    @ViewBuilder private func reply(_ turn: WidgetChatTurn) -> some View {
        // Reserve one Dynamic Type line at send, before the existing answer-top
        // scroll is clamped. Streaming and completion never have to chase it.
        let text = turn.reply ?? ""
        if !text.isEmpty || (session.isGenerating && turn.id == session.turns.last?.id) {
            Text(text.isEmpty ? "\u{00A0}" : text)
                .lineSpacing(3)
                .accessibilityHidden(text.isEmpty)
                .fixedSize(horizontal: false, vertical: true)
                .font(theme.body(size: 17))
                .foregroundStyle(text.isEmpty ? Color.clear : theme.text)
                .frame(maxWidth: .infinity, alignment: .leading)
        }

        if turn.id == session.turns.last?.id, let question = session.question, !question.options.isEmpty {
            answerOptions(question)
        }
    }

    /// Likely answers to a question from Sill. One tap sends it. Typing
    /// another answer always works.
    private func answerOptions(_ question: ChatQuestion) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(question.options, id: \.self) { option in
                Button {
                    dismissComposerKeyboard()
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
        return VStack(alignment: .leading, spacing: Self.answerGap) {
            if isCurrent && canPreviewCurrent {
                previewLink
            } else {
                // Keep the action row useful even for a rename-only edit.
                // The tile already announces the full name and size.
                Text(revision.design.name)
                    .font(theme.body(size: 15).weight(.semibold))
                    .foregroundStyle(theme.textMuted)
                    .lineLimit(1)
                    .frame(maxWidth: tileWidth(revision.size), minHeight: 44, alignment: .leading)
                    .accessibilityHidden(true)
            }
            buildCard(design: revision.design, earlier: isCurrent ? nil : revision)
        }
    }

    private func tileWidth(_ size: WidgetSize) -> CGFloat {
        size == .small ? 165 : min(size.tileWidth, 440)
    }

    private var canPreviewCurrent: Bool {
        !session.isGenerating && session.chatDesign != nil && (!isOnboarding || session.chatCanSave)
    }

    private var answerSize: WidgetSize {
        session.isGenerating ? (session.presentation?.size ?? session.chatSize) : session.chatSize
    }

    private var loadingLabel: String {
        let revision = session.presentation?.revision ?? !session.availableSizes.isEmpty
        return revision ? "Updating your widget" : "Building your widget"
    }

    private var canAnimateAnswer: Bool {
        active && !reduceMotion && !voiceOver && !scrolling && !stepsExpanded
            && markVisible && tilePosition == .visible && watchedAttempt != nil
            && watchedAttempt == session.presentation?.attempt
    }

    private var previewLabel: some View {
        HStack(spacing: 5) {
            Text("Preview").font(theme.body(size: 15).weight(.semibold))
            Image(systemName: "chevron.right").font(.caption2).accessibilityHidden(true)
        }
        .foregroundStyle(SillTheme().pearlLabel)
        .padding(.horizontal, 9)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    private var previewLink: some View {
        Button(action: onPreview) {
            previewLabel.background {
                if resultTitle != nil {
                    SillPreviewBacking()
                }
            }
        }
        .buttonStyle(PressButtonStyle())
        .accessibilityIdentifier("chat-preview-action")
        .fixedSize(horizontal: true, vertical: false)
        .frame(maxWidth: tileWidth(answerSize), alignment: .trailing)
    }

    private func buildCard(design: WidgetDesign, earlier: SillChatSession.Revision? = nil) -> some View {
        let loading = session.isGenerating && earlier == nil
        let current = !loading && earlier == nil
        let size = earlier?.size ?? answerSize
        let live = session.shownLive(for: earlier)
        let label = earlier == nil ? "Open preview" : "Preview earlier version"
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                guard !session.isGenerating, earlier != nil || canPreviewCurrent else { return }
                if let earlier { session.preview(earlier) }
                onPreview()
            } label: {
                SillWidgetTile(
                    design: design, size: size, appearance: widgetAppearance,
                    weather: live.weather, health: live.health, web: live.web,
                    phone: live.phone ?? PhoneValues(), state: earlier == nil ? session.shownState : nil
                )
                .frame(maxWidth: tileWidth(size))
                .shadow(color: .black.opacity(loading ? 0 : 0.08), radius: 5, y: 3)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressButtonStyle(surface: .card))
            .accessibilityLabel(loading ? loadingLabel : "\(label), \(design.name), \(size.title)")
            .accessibilityHint(earlier != nil && !session.isGenerating ? "Open to review or save this version." : "")
            .accessibilityIdentifier(earlier != nil ? "preview-earlier-widget" : (loading ? "generation-loading" : "open-preview"))
            .accessibilityRemoveTraits(loading ? .isButton : [])
            .disabled(earlier == nil ? !canPreviewCurrent : session.isGenerating)
            .contextMenu {
                if current { appearanceToggle }
                if current, !session.hasUnsent, session.question == nil, session.errorMessage == nil {
                    ForEach(["Make it simpler", "Make the text bigger", "Try different colors"], id: \.self) { edit in
                        Button(edit) {
                            session.prompt = edit
                            composerFocused = true
                        }
                    }
                }
                if current, session.canUndo {
                    Button("Undo last change", systemImage: "arrow.uturn.backward") {
                        session.sendTapped("Undo that")
                    }
                }
            }
            .allowsHitTesting(!loading)
            if current { exampleNote(design, live: live) }
        }
    }

    private var resultTitle: String? {
        guard canShowBuild, canPreviewCurrent, !currentAlreadyShown, session.errorMessage == nil,
              let build = session.presentation, build.committedAt != nil,
              watchedAttempt == build.attempt, session.latestDesignTurn == build.turn,
              session.turns.last?.id == build.turn,
              session.chatDesign?.layout(for: session.chatSize) != nil else { return nil }
        return build.revision ? "Updated" : "Ready"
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
    @ViewBuilder private func exampleNote(_ design: WidgetDesign, live: DraftLiveValues) -> some View {
        if design.bindings?.weather != nil, live.weather == nil {
            Text(session.isLoadingLive ? "Loading live weather" : "Example weather. The live weather could not load.")
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
                .padding(.top, 8)
        }
        // Allowed, but nothing there: dashes alone look like a fault.
        if design.bindings?.music != nil, !session.isLoadingLive, !session.isGenerating,
           let music = live.phone?.music, music.status == "ok", music.items.isEmpty {
            Text("Apple Music has no recent songs on this iPhone. Sill can't see what you play in Spotify or other apps.")
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
                .padding(.top, 8)
        }
    }

    private struct BuildPhase: Equatable {
        let attempt: UUID?
        let title: String?
    }

    /// A gap between events has no running step. An unknown running step
    /// is different and must replace the previous verb immediately.
    private var phaseTitle: String? {
        guard let step = session.steps.last(where: { $0.status == .running }) else { return nil }
        switch step.id {
        case "data": return "Researching"
        case "design", "art-plan": return "Designing"
        case "pen", "art": return "Drawing"
        case "check", "look": return "Checking"
        case "repair": return "Fixing"
        case "revise": return "Refining"
        default: return step.id.hasPrefix("tool-") ? "Looking up data" : "Working"
        }
    }

    private var buildSteps: some View {
        let result = resultTitle
        let phase = BuildPhase(attempt: session.isGenerating && active && watchedAttempt == session.presentation?.attempt
                               ? watchedAttempt : nil,
                               title: phaseTitle)
        let previous = heldPhase?.attempt == phase.attempt ? heldPhase?.title : nil
        let title = session.isGenerating ? (phase.title ?? previous ?? "Working") : (result ?? "Build steps")
        let moving = canAnimateAnswer && (session.isGenerating || result != nil)
        return VStack(alignment: .leading, spacing: 10) {
            let label = HStack(spacing: 10) {
                SillWorkingMark(
                    start: moving ? session.buildStarted : nil,
                    // Visibility gates motion. A settled check stays with its word.
                    committedAt: result == nil ? nil : session.presentation?.committedAt,
                    revision: session.presentation?.revision == true,
                    wide: answerSize == .medium
                )
                .onGeometryChange(for: Bool.self) { geometry in
                    guard let bounds = geometry.bounds(of: .scrollView) else { return false }
                    return bounds.intersects(CGRect(origin: .zero, size: geometry.size))
                } action: { markVisible = $0 }
                if textSize.isAccessibilitySize && session.steps.isEmpty {
                    // Without streamed steps there's no longer phase to reserve.
                    Text(title)
                        .font(theme.body(size: 16).weight(.medium))
                        .foregroundStyle(result != nil ? theme.text : theme.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    SillBuildWord(title: title, committed: result != nil,
                                  revision: session.presentation?.revision == true)
                }
                if !session.steps.isEmpty {
                    Image(systemName: stepsExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption)
                        .foregroundStyle(theme.textMuted)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())

            let controls = Group {
                if session.steps.isEmpty {
                    label
                } else {
                    Button {
                        withAnimation(Motion.out(Motion.Duration.fast, reduceMotion: reduceMotion)) {
                            stepsExpanded.toggle()
                        }
                    } label: { label }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Build steps")
                    .accessibilityValue((title == "Build steps" ? "" : title + ", ") + (stepsExpanded ? "Expanded" : "Collapsed"))
                    .accessibilityIdentifier("build-steps")
                }
                if canPreviewCurrent && !currentAlreadyShown {
                    previewLink.fixedSize(horizontal: answerSize == .small && !textSize.isAccessibilitySize,
                                          vertical: false)
                } else if session.isGenerating && textSize.isAccessibilitySize {
                    previewLabel.hidden().accessibilityHidden(true)
                }
            }
            let row = HStack(spacing: 8) { controls }
            Group {
                if textSize.isAccessibilitySize {
                    ViewThatFits(in: .horizontal) {
                        row
                        VStack(alignment: .leading, spacing: 0) { controls }
                    }
                } else {
                    row
                }
            }
            // A 165-point Small tile cannot fit both controls. Keep the
            // status legible and use the available row in that case.
            .frame(maxWidth: answerSize == .small ? nil : tileWidth(answerSize), alignment: .leading)
            .task(id: phase) {
                guard phase.attempt != nil, phase.title != "Working" else {
                    heldPhase = nil
                    return
                }
                if phase.title != nil {
                    heldPhase = phase
                } else if previous != nil {
                    // Bridge short gaps only. A new phase, retry or terminal
                    // state cancels this task and wins in the same render.
                    do { try await Task.sleep(for: .seconds(Motion.Duration.standard)) }
                    catch { return }
                    guard !Task.isCancelled else { return }
                    heldPhase = nil
                }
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
            Group {
                if !textSize.isAccessibilitySize && !suggestions.isEmpty {
                    suggestionsRow
                }
                if session.isPhotoLoading {
                    photoLoadingChip
                } else if let attachment = session.attachment {
                    attachmentChip(attachment.name)
                }
                if let problem = session.photoProblem {
                    Text(problem).font(theme.body(size: 13)).foregroundStyle(theme.warning)
                        .accessibilityIdentifier("photo-error")
                        .padding(.horizontal, 16)
                }
            }
            .allowsHitTesting(!showAttachMenu)
            .accessibilityHidden(showAttachMenu)
            composerRow
                // The field's glass can paint over a sibling inside the container.
                // Anchor outside it, still within the composer's keyboard movement.
                .overlay(alignment: textSize.isAccessibilitySize ? .topLeading : .bottomLeading) {
                    attachmentMenuHost
                }
                .padding(.horizontal, 16)
                .zIndex(1)
        }
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(canvasBackground)
        // Let keyboard avoidance move the whole composer, including a menu
        // inserted mid-dismissal. The reveal and glyph rotation stay local.
        .geometryGroup()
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
                    if session.chatCanSave {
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
                .controlSize(textSize.isAccessibilitySize ? .small : .regular)
                .padding(.vertical, 6)
                .accessibilityHidden(true)
            ViewThatFits(in: .horizontal) {
                if textSize < .accessibility5 {
                    Text("Adding photo")
                }
                Text("Photo")
            }
            .font(theme.body(size: 15).weight(.medium))
            .foregroundStyle(theme.text)
            .lineLimit(1)
            .accessibilityLabel("Adding photo")
            .accessibilityIdentifier("photo-loading")
            chipRemoveButton("Cancel adding photo") { session.cancelPhotoLoad() }
                .accessibilityIdentifier("cancel-photo")
        }
        .padding(.leading, 14)
        .padding(.trailing, 2)
        .background(fillColor, in: Capsule())
        .padding(.horizontal, 16)
    }

    @ViewBuilder private func chipRemoveButton(_ label: String, action: @escaping () -> Void) -> some View {
        let mark = Image(systemName: "xmark")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(theme.textMuted)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        // Keep the chip in place under the reveal. Recreate its button on
        // close so it can't retain the covered control's inactive hit target.
        if showAttachMenu {
            mark
        } else {
            Button(action: action) { mark }
                .buttonStyle(PressButtonStyle())
                .accessibilityLabel(label)
        }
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
            HStack(spacing: 0) {
                ForEach(suggestions, id: \.self) { suggestion in
                    Button {
                        session.prompt = suggestion
                        composerFocused = true
                    } label: {
                        HStack(spacing: 8) {
                            if suggestion == Self.createStarters.first {
                                Image(systemName: "sun.max").foregroundStyle(theme.accent)
                            }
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
                    .containerRelativeFrame(.horizontal, alignment: .leading)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .padding(.horizontal, 16)
    }

    @ViewBuilder private var composerRow: some View {
        if #available(iOS 26, *) {
            GlassEffectContainer(spacing: 8) { composerInner }
                // A bottom-aligned field can grow behind the menu. At
                // accessibility sizes both layouts anchor the plus at the top.
                .onGeometryChange(for: Bool.self) { geometry in
                    geometry.size.height <= Self.attachButtonSize
                } action: { clears in
                    fieldClearsMenu = clears
                }
        } else {
            composerInner
        }
    }

    private static let attachMenuWidth: CGFloat = 280
    private static let attachButtonSize: CGFloat = 50
    private static let attachGap: CGFloat = 6

    private var attachAnimation: Animation? {
        Motion.out(showAttachMenu ? Motion.Duration.standard : Motion.Duration.exit, reduceMotion: reduceMotion)
    }

    private struct AttachmentReveal: ViewModifier, Animatable {
        @Environment(\.theme) var theme
        @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
        let clearsField: Bool
        var progress: CGFloat

        var animatableData: CGFloat {
            get { progress }
            set { progress = newValue }
        }

        @ViewBuilder private func surface(_ rows: some View) -> some View {
            let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
            if #available(iOS 26, *), !reduceTransparency, clearsField {
                // The 6pt gap is inside the composer's 8pt blending distance.
                GlassEffectContainer(spacing: 0) {
                    rows.glassEffect(.regular, in: shape)
                }
            } else {
                rows.background(theme.surface, in: shape)
                    .overlay { shape.strokeBorder(theme.rule, lineWidth: 0.5).allowsHitTesting(false) }
                    .shadow(color: .black.opacity(0.18), radius: 24, x: 0, y: 10)
            }
        }

        func body(content: Content) -> some View {
            // Pivot through the button center regardless of Dynamic Type height.
            let radius = SillChatScreen.attachButtonSize / 2
            let anchor = UnitPoint(x: radius / SillChatScreen.attachMenuWidth, y: 1)
            let scale = 0.92 + 0.08 * progress
            // Reach full material strength before labels appear, even mid-reversal.
            return surface(content.opacity(Double(max(0, 2 * progress - 1))))
                .opacity(Double(min(1, 2 * progress)))
                .scaleEffect(scale, anchor: anchor)
                .offset(y: (radius + SillChatScreen.attachGap) * (1 - scale))
        }
    }

    private var attachMenu: some View {
        VStack(alignment: .leading, spacing: 2) {
            attachRow(symbol: "camera", title: "Camera") { openCamera() }
            attachRow(symbol: "photo", title: "Photos") { openPhotos() }
            attachRow(symbol: "folder", title: "Files") { showFileImporter = true }
        }
        .padding(8)
        .frame(width: Self.attachMenuWidth, alignment: .leading)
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

    private func dismissComposerKeyboard() {
        // A transcript tap can beat the size request's presentation callback.
        if pendingSizePrompt != nil { pendingSizePrompt = nil }
        guard composerFocused else { return }
        // Start keyboard travel before SwiftUI lays out the new menu or message.
        // Resigning the field updates its FocusState through the normal binding.
        if !UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                            to: nil, from: nil, for: nil) {
            composerFocused = false
        }
    }

    private func toggleAttachMenu() {
        if showAttachMenu {
            showAttachMenu = false
        } else {
            dismissComposerKeyboard()
            showAttachMenu = true
        }
    }

    // Keep the trigger at the top leading corner in both arrangements, so
    // even a two-line draft clears the menu outside the glass container.
    private struct AccessibleComposerLayout: Layout {
        private func inlineWidth(_ subviews: Subviews) -> CGFloat {
            let button = subviews[0].sizeThatFits(.unspecified)
            let prompt = subviews[2].sizeThatFits(.unspecified)
            // Reserve the field inset, gap and padded Send slot, plus half
            // a prompt of typing room. The draft never participates in fit.
            let chrome: CGFloat = 16 + 8 + 44 + 3
            return button.width + 8 + chrome + 1.5 * prompt.width
        }

        private func fieldOrigin(width: CGFloat, subviews: Subviews) -> CGPoint {
            let button = subviews[0].sizeThatFits(.unspecified)
            if width >= inlineWidth(subviews) {
                return CGPoint(x: button.width + 8, y: 0)
            }
            return CGPoint(x: 0, y: button.height + 8)
        }

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
            let width = proposal.width.flatMap { $0.isFinite ? $0 : nil }
                ?? inlineWidth(subviews)
            let origin = fieldOrigin(width: width, subviews: subviews)
            let field = subviews[1].sizeThatFits(.init(width: width - origin.x, height: nil))
            return CGSize(width: width, height: origin.y + field.height)
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
            let origin = fieldOrigin(width: bounds.width, subviews: subviews)
            subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: .unspecified)
            subviews[1].place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y),
                              anchor: .topLeading, proposal: .init(width: bounds.width - origin.x, height: nil))
            subviews[2].place(at: bounds.origin, anchor: .topLeading, proposal: .unspecified)
        }
    }

    private static let shortPrompt = "Message"

    @ViewBuilder private var composerInner: some View {
        if exhausted {
            composerField
        } else if textSize.isAccessibilitySize {
            AccessibleComposerLayout {
                composerPlusButton
                composerField
                Text(Self.shortPrompt).font(theme.body(size: 17))
                    .hidden().accessibilityHidden(true).allowsHitTesting(false)
            }
        } else {
            HStack(alignment: .bottom, spacing: 8) {
                composerPlusButton
                composerField
            }
        }
    }

    // Interactive glass can spring back from the keyboard's old position.
    // Keep contact local to the surface, independent of the glyph's turn.
    private struct AttachmentButtonStyle: ButtonStyle {
        @Environment(\.theme) private var theme
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

        func makeBody(configuration: Configuration) -> some View {
            let pressed = configuration.isPressed
            let contact = reduceTransparency ? theme.rule : theme.text.opacity(0.18)
            let resting = reduceTransparency ? theme.surface : Color.clear
            return configuration.label
                .background {
                    Circle()
                        .fill(pressed ? contact : resting)
                        .animation(pressed ? nil : Motion.out(Motion.Duration.exit, reduceMotion: reduceMotion),
                                   value: pressed)
                }
                .sillGlass(in: Circle())
                .contentShape(Circle())
        }
    }

    private var composerPlusButton: some View {
        Button(action: toggleAttachMenu) {
            Image(systemName: "plus")
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(theme.text)
                .rotationEffect(.degrees(showAttachMenu ? 45 : 0))
                .animation(attachAnimation, value: showAttachMenu)
                .frame(width: Self.attachButtonSize, height: Self.attachButtonSize)
        }
        .buttonStyle(AttachmentButtonStyle())
        // Keep the button's accessibility bounds independent of the rotating glyph.
        .contentShape(.accessibility, Circle())
        .accessibilityLabel(showAttachMenu ? "Close attachments" : "Attach a photo or file")
        .accessibilityIdentifier("composer-plus")
        .accessibilityFocused($plusFocused)
        .onChange(of: attaching) { _, shown in
            if !shown && !composerFocused && voiceOver { plusFocused = true }
        }
    }

    private var attachmentMenuHost: some View {
        // Match the plus bounds without changing the row's layout or hit targets.
        Color.clear
            .frame(width: Self.attachButtonSize, height: Self.attachButtonSize)
            .allowsHitTesting(false)
            .overlay(alignment: .bottomLeading) {
                if showAttachMenu {
                    let clears = textSize.isAccessibilitySize || fieldClearsMenu
                    attachMenu
                        .fixedSize()
                        .accessibilityElement(children: .contain)
                        .accessibilityAddTraits(.isModal)
                        .accessibilityAction(.escape) { showAttachMenu = false }
                        .transition(.modifier(active: AttachmentReveal(clearsField: clears, progress: 0),
                                              identity: AttachmentReveal(clearsField: clears, progress: 1)))
                }
            }
            .offset(y: -(Self.attachButtonSize + Self.attachGap))
            .animation(attachAnimation, value: showAttachMenu)
            // Gate the host even while SwiftUI retains an exiting panel.
            .allowsHitTesting(showAttachMenu)
            .accessibilityHidden(!showAttachMenu)
    }

    private var composerField: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField(
                placeholderText, text: $session.prompt,
                prompt: Text(textSize.isAccessibilitySize ? Self.shortPrompt : placeholderText).foregroundStyle(placeholderColor),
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
            .buttonStyle(PressButtonStyle(surface: .filled))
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
                dismissComposerKeyboard()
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
            .buttonStyle(PressButtonStyle(surface: .filled))
            .disabled(!canSend)
            .opacity(canSend ? 1 : 0.35)
            .accessibilityLabel("Send prompt")
            .accessibilityHint(session.isPhotoLoading ? "Available once the photo is added." : "")
            .accessibilityIdentifier("send-prompt")
        }
    }
}

private struct ChatScrollActivity: ViewModifier {
    @Binding var scrolling: Bool
    let onDrag: () -> Void

    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 18, *) {
            content.onScrollPhaseChange { _, phase in
                if phase == .interacting { onDrag() }
                scrolling = phase.isScrolling
            }
        } else {
            content.simultaneousGesture(DragGesture()
                .onChanged { _ in
                    if !scrolling { onDrag() }
                    scrolling = true
                }
                .onEnded { _ in scrolling = false })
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
