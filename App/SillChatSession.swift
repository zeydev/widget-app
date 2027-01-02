import AccountKit
import AppConfigKit
import BillingKit
import Foundation
import Observation
import SharedStore
import ShellKit
import SwiftUI
import TelemetryKit
import UIKit
import WidgetCore

/// Observable wrapper around `WidgetChatState`. This class owns the prompt
/// binding, the generation task, and test-only failure and timing switches.
/// Turn handling, retry and stop rules, and save eligibility live in
/// `WidgetChatState` in WidgetCore, where they are unit tested.
@MainActor
@Observable
final class SillChatSession {
    /// The same for the life of the chat, also after a relaunch. A new widget
    /// is saved under it.
    let draftID: String
    let widgetID: String?
    /// How many turns the saved widget had before this chat.
    private let savedTurns: Int
    /// An offered sentence that was filled in for the person. Leaving it
    /// untouched is not work to keep.
    @ObservationIgnored private var starter: String?
    /// Writes this chat to disk. Nil in onboarding, which keeps its own draft.
    @ObservationIgnored var autosave: SillDraftAutosave?
    /// Came back after Sill was closed and was not opened since.
    private(set) var isRecovered = false
    private let initialSize: WidgetSize
    private let initialSizes: [WidgetSize]
    var requestedSizeLabel: String {
        initialSizes.count > 1 ? "\(initialSizes.count) sizes" : size.title
    }
    // The transcript stays visible underneath an earlier preview during navigation.
    var chatDesign: WidgetDesign? { state.design }
    var chatCanSave: Bool { state.canSave }
    var chatSize: WidgetSize {
        get { state.previewSize(initial: initialSize) }
        set { state.selectPreviewSize(newValue) }
    }
    var size: WidgetSize {
        get { previewRevision?.size ?? chatSize }
        set {
            if previewRevision != nil { previewRevision?.size = newValue }
            else { chatSize = newValue }
        }
    }
    private var sizes: [WidgetSize] {
        let settled = state.settledSizes
        return settled.isEmpty ? initialSizes : settled
    }
    private let testOptions: SillUITestOptions
    private let generator: any WidgetGenerating
    private let asyncGenerator: (any AsyncWidgetGenerating)?
    var isKyotoTrial: Bool {
        #if SILL_TESTFLIGHT
        return asyncGenerator is KyotoTrial
        #else
        return false
        #endif
    }

    private let billing: BillingService?
    private let allowance: BuildAllowanceController?
    @ObservationIgnored private var shouldFailOnce: Bool
    @ObservationIgnored private var generation: Task<Void, Never>?
    /// The build this chat holds. One that could not be given back stays in the
    /// kept draft and is tried again before the next build, or at the next launch.
    @ObservationIgnored private var held = HeldBuild()
    // Other chats can reserve, land or refund on the same controller.
    var allowanceStatus: BuildAllowanceStatus? { allowance?.status }
    var allowanceBlockMessage: String? {
        if let error = allowance?.errorMessage { return error }
        guard let status = allowanceStatus, status.isAtLimit else { return nil }
        return status.limitMessage
    }
    /// Asset id of the photo attached at send time. The generator decides
    /// where it goes, or only borrows its colors; without a live generator
    /// it sits behind the sample (`featuringPhoto`). Retained across
    /// failure/retry; cleared when applied or on stop. Nil means text-only
    /// (unchanged behavior).
    @ObservationIgnored var featuredAssetID: String?
    /// The attached file was no picture Sill can open.
    @ObservationIgnored var attachedUnreadable = false
    /// Asset id of a picture the generator found on the web for this turn.
    @ObservationIgnored private var pendingWebPicture: PendingChatPhoto?
    private var webPictureID: String? { pendingWebPicture?.id }
    /// The same picture for the review renders. A photo the user attached never goes there.
    @MainActor private static var webPicture: UIImage?
    /// Small copy of the attached photo, for the sent message.
    @ObservationIgnored private var attachedThumbnail: UIImage?
    /// What was attached to which message.
    private(set) var pictures: [UUID: UIImage] = [:]
    /// The stored photo behind each of `pictures`.
    @ObservationIgnored private var pictureAssets: [String: String] = [:]
    /// Picked in the composer and not sent yet.
    private(set) var attachment: ChatDraft.Attachment?
    private(set) var attachmentThumbnail: UIImage?
    /// The picked photo until it is sent, in case its file could not be written yet.
    @ObservationIgnored private var attachmentJPEG: Data?
    /// The kept draft never names a photo that is not on disk.
    @ObservationIgnored private(set) var isAttachmentStored = false
    /// Why the picked photo cannot be sent right now.
    private(set) var photoProblem: String?
    /// The newest pick failed, so the photo on hand is the one before it. It is
    /// not sent before the person says so.
    @ObservationIgnored private var isEarlierPhoto = false
    var isAskingToSendEarlierPhoto = false
    private var photoLoad: Task<Void, Never>?
    /// Only the newest pick may land in the composer.
    @ObservationIgnored private var photoLoadID = 0
    @ObservationIgnored private var liveBindings: Bindings?
    @ObservationIgnored private var liveTask: Task<Void, Never>?
    /// Live values the server sent along for the review pictures. The design's
    /// own link only answers once the build is done.
    @ObservationIgnored private var draftWeb: [String: JSONValue]?
    /// Set in first-run onboarding, where only a few changes are free. Called
    /// instead of starting another one; the sentence stays in `prompt`.
    @ObservationIgnored var onNeedsPlan: (() -> Void)?
    @ObservationIgnored private var changeAfterPlan: (sentence: String, photo: ChatDraft.Attachment?)?
    /// A Developer menu walkthrough keeps its own chat after a pretend purchase.
    @ObservationIgnored var isOnboardingSimulation = false
    private var state: WidgetChatState
    /// Real values for the design on screen. See `DraftLiveValues`.
    private var currentLive = DraftLiveValues()
    var live: DraftLiveValues { previewRevision?.live ?? currentLive }

    /// ChatDraft has no mapping between its undo stack and turn IDs. Keep
    /// exact renderings for the completed turns seen in this session only.
    struct Revision {
        let design: WidgetDesign
        var size: WidgetSize
        let live: DraftLiveValues
        let turnID: UUID?
        var restoredSize: WidgetSize?
    }

    private(set) var revisions: [UUID: Revision] = [:]
    private(set) var startingRevision: Revision?
    private(set) var previewRevision: Revision?
    private(set) var latestDesignTurn: UUID?
    var focusSizeRequest = false

    /// The generator recognizes standalone size requests. Never join one
    /// to an unsent edit or submit the user's pending photo with it.
    var canRequestSize: Bool {
        guard !isGenerating, state.question == nil, previewRevision == nil, !hasUnsent else { return false }
        return WidgetSize.allCases.contains { $0.isAvailable && state.design?.layout(for: $0) == nil }
    }

    func requestSize(_ size: WidgetSize) {
        guard canRequestSize, size.isAvailable, state.design?.layout(for: size) == nil else { return }
        let article = size == .extraLarge ? "an" : "a"
        prompt = "Make \(article) \(size.title.lowercased()) version too."
        focusSizeRequest = true
    }

    /// Keep size-addition requests intact for the bridge's size parser.
    /// Only an unqualified edit defaults to the canvas shown in chat.
    private func editingSize(for request: ChatRequest) -> WidgetSize? {
        guard availableSizes.count > 1,
              SampleWidgetGeneration.requestedSizes(request.prompt) == nil else { return nil }
        let words = Set(request.sentence.lowercased().split { !$0.isLetter }.map(String.init))
        let explicitScope: Set<String> = [
            "small", "medium", "large", "extralarge", "xl", "square", "wide", "rectangle",
            "rectangular", "both", "all", "every", "each", "sizes", "versions", "layouts",
        ]
        return words.isDisjoint(with: explicitScope) ? size : nil
    }

    private func sharesResources(_ first: WidgetDesign, _ second: WidgetDesign) -> Bool {
        first.version == second.version && first.data == second.data &&
            first.bindings == second.bindings && first.palette == second.palette &&
            first.paletteDark == second.paletteDark
    }

    /// A layout may refer to shared data, colors or bindings. Only swap
    /// sibling layouts back when their resources are unchanged.
    private func keepingOtherSizes(
        _ candidate: WidgetDesign, existing: WidgetDesign?, target: WidgetSize?
    ) -> WidgetDesign {
        guard let target, let existing, sharesResources(existing, candidate),
              let layout = candidate.layouts[target] else { return candidate }
        var result = candidate
        result.layouts = existing.layouts
        result.layouts[target] = layout
        var art = existing.art ?? [:]
        art[target] = candidate.art?[target]
        result.art = art.isEmpty ? nil : art
        return result
    }

    /// Only the preview reads this selection. Autosave continues to write
    /// the full current state, even when the user backs out of an old preview.
    func preview(_ revision: Revision?) {
        guard let revision, var current = state.design else {
            previewRevision = nil
            return
        }
        let earlier = revision.design
        let size = revision.size
        // A size can move independently only if its shared resources still
        // resolve identically. Otherwise offer the intact earlier version.
        guard sharesResources(earlier, current), earlier.lockScreen == current.lockScreen,
              let layout = earlier.layouts[size] else {
            previewRevision = revision
            return
        }
        current.layouts[size] = layout
        var art = current.art ?? [:]
        art[size] = earlier.art?[size]
        current.art = art.isEmpty ? nil : art
        if current.layouts.count == 1 { current.name = earlier.name }
        previewRevision = Revision(
            design: current, size: size, live: currentLive,
            turnID: revision.turnID, restoredSize: size
        )
    }

    private func rememberCurrentDesign() {
        guard let design = state.design, !state.isGenerating else { return }
        let turnID = latestDesignTurn ?? (state.question == nil ? state.completedTurns.last?.id : nil)
        let revision = Revision(design: design, size: size, live: currentLive, turnID: turnID)
        if let turnID {
            latestDesignTurn = turnID
            revisions[turnID] = revision
        } else {
            startingRevision = revision
        }
    }

    /// The values that belonged to the design before the running build.
    @ObservationIgnored private var settledLive = DraftLiveValues()
    private(set) var isLoadingLive = false
    private(set) var buildStarted: Date?
    private(set) var buildSeconds: Int?

    private(set) var hasPartialDesign = false

    // Presentation only. A restored build never goes through generate().
    struct BuildPresentation {
        let attempt: UUID
        let turn: UUID
        let size: WidgetSize
        let revision: Bool
        var committedAt: Date?
    }
    private(set) var presentation: BuildPresentation?

    // Onboarding sends just before presenting chat. Allow that first
    // appearance to watch, but never re-arm on return from another screen.
    @ObservationIgnored private var lastWatchedAttempt: UUID?
    func watchBuild() -> UUID? {
        guard isGenerating, let attempt = presentation?.attempt, attempt != lastWatchedAttempt else { return nil }
        lastWatchedAttempt = attempt
        return attempt
    }

    private func beginPresentation(_ attempt: UUID, turn: UUID) {
        var footprint = size
        if state.design != nil, let prompt = state.lastRequest?.prompt,
           let requested = SampleWidgetGeneration.requestedSizes(prompt) {
            let added = requested.filter { $0.isAvailable && !availableSizes.contains($0) }
            footprint = added.contains(.medium) ? .medium : added.first ?? size
        }
        presentation = BuildPresentation(attempt: attempt, turn: turn, size: footprint, revision: state.design != nil)
    }

    var steps: [BuildStep] { state.progress.steps }
    /// What the last build found no live source for.
    var missing: String? { state.progress.missing }
    /// The question Sill waits on, once it can be answered.
    var question: ChatQuestion? {
        state.isGenerating || state.errorMessage != nil ? nil : state.question
    }
    /// The newest request in full, including answers to questions.
    var lastSentence: String? { state.lastRequest?.sentence }
    var prompt: String
    var turns: [WidgetChatTurn] { state.turns }
    var design: WidgetDesign? { previewRevision?.design ?? chatDesign }
    var isGenerating: Bool { state.isGenerating }
    var errorMessage: String? { state.errorMessage }

    var isEditing: Bool { widgetID != nil }
    var title: String { design?.name ?? "New widget" }
    var availableSizes: [WidgetSize] { state.settledSizes.filter(\.isAvailable) }
    var hasChanges: Bool { previewRevision != nil || state.hasChanges }
    var changes: Int { state.changes }
    var canSave: Bool { previewRevision == nil ? chatCanSave : !isGenerating }
    var completedTurns: [WidgetChatTurn] { state.completedTurns }
    /// Set once the design is in the library.
    @ObservationIgnored var isSaved = false
    /// True while leaving would lose work. The library then keeps this chat.
    var isUnfinished: Bool {
        !isSaved && (state.isUnfinished || state.turns.count > savedTurns || hasUnsent)
    }
    /// Typed or attached, but not sent.
    var hasUnsent: Bool { attachment != nil || isPhotoLoading || hasTyped }
    var hasTyped: Bool {
        !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && prompt != starter
    }
    /// A picked photo is on its way to the composer. Nothing is sent until it
    /// is there, and leaving the chat keeps it coming.
    var isPhotoLoading: Bool { photoLoad != nil }
    /// UI tests cannot drive the system photo picker.
    var holdsPhotoForTests: Bool { testOptions.holdPhoto }
    var spoilsSecondPhotoForTests: Bool { testOptions.spoilSecondPhoto }
    /// Editing the failed sentence would replace what is in the composer.
    var isAskingToReplace = false
    var showsHomeScreenOnly = false
    /// Saving now would leave this behind. Nil when everything is in the design.
    var leftOutOfSave: String? {
        if let revision = previewRevision {
            let ending = hasUnsent || question != nil || state.errorMessage != nil
                ? " This ends the chat and leaves out unfinished requests or photos." : ""
            if let restored = revision.restoredSize {
                return "Save the earlier \(restored.title) version? Other sizes and the conversation will stay." + ending
            }
            return "This version uses different shared content. Saving it replaces all sizes, including any added later. Your conversation will stay." + ending
        }
        if question != nil {
            return "Sill still has a question for you. Saving now keeps the widget as it is and ends this chat."
        }
        guard hasUnsent else { return nil }
        return "You have a message or photo you haven't sent. Saving now keeps the widget as it is and removes what you haven't sent."
    }
    /// What to keep of this chat for later. Nil when there is nothing to lose.
    var unfinishedDraft: ChatDraft? {
        guard isUnfinished else { return nil }
        let attachment = isAttachmentStored ? self.attachment : nil
        // Only a photo that is not on disk: nothing could be brought back.
        if attachment == nil, prompt.isEmpty, !state.isUnfinished, state.turns.count <= savedTurns { return nil }
        // Afterwards the photo is part of the design or was only borrowed from.
        var turnPhoto: ChatDraft.Attachment?
        if state.keepsTurnPhoto, featuredAssetID != nil || attachedUnreadable {
            turnPhoto = .init(name: "Photo", assetID: featuredAssetID)
        }
        let shown = Set(state.turns.map(\.id.uuidString))
        return ChatDraft(
            id: draftID, widgetID: widgetID, updatedAt: .now, size: initialSize, sizes: initialSizes,
            savedTurns: savedTurns, prompt: prompt, attachment: attachment, turnPhoto: turnPhoto,
            pictures: pictureAssets.filter { shown.contains($0.key) },
            reservation: held.reservation.map { .init(id: $0.id, createdAt: $0.createdAt) },
            chat: state.snapshot
        )
    }
    /// A finished new widget whose values are in. Once its chat is closed the
    /// library saves it without asking. Edits to a saved one still ask, and so
    /// does a chat that has something unsent or was not seen since a relaunch.
    var isReadyToKeep: Bool {
        previewRevision == nil && !isSaved && !isEditing && !isRecovered
            && !hasUnsent && photoProblem == nil && canSave && state.question == nil && !isLoadingLive
    }
    /// Photos only this chat uses. The asset sweep must leave them alone.
    var assetIDs: Set<String> {
        (state.design?.referencedAssetIDs ?? [])
            .union(revisions.values.flatMap { $0.design.referencedAssetIDs })
            .union(startingRevision?.design.referencedAssetIDs ?? [])
            .union([featuredAssetID, webPictureID, attachment?.assetID, state.questionPhoto?.assetID].compactMap { $0 })
            .union(pictureAssets.values)
    }
    private var warningKey: String? {
        allowance.map { "Sill.chatWarning.\($0.ownerId).\(entitlementSignature)" }
    }

    private var warnedInThisChat: String?
    private var warningPeriod: String? {
        guard !isGenerating, let status = allowanceStatus,
              status.shouldWarn, !status.isAtLimit, status.committed > 0 else { return nil }
        return status.periodKey + entitlementSignature
    }

    func markWarningSeen() {
        guard let warningKey, let warningPeriod else { return }
        warnedInThisChat = warningPeriod
        UserDefaults.standard.set(warningPeriod, forKey: warningKey)
    }

    var allowanceWarningText: String? {
        guard let warningPeriod, let warningKey else { return nil }
        if warnedInThisChat != warningPeriod,
           UserDefaults.standard.string(forKey: warningKey) == warningPeriod { return nil }
        return allowanceStatus?.warningText
    }

    /// Observable signature so the chat screen refreshes its warning/limit
    /// message when RevenueCat's entitlement or trial/paid phase changes.
    var entitlementSignature: String {
        "\(billing?.isPremium ?? false)-\(billing?.premiumPhase.rawValue ?? PremiumPhase.none.rawValue)"
    }

    init(
        choice: WidgetSizeChoice, prompt: String?, testOptions: SillUITestOptions,
        selectedSizes: [WidgetSize]? = nil,
        generator: (any WidgetGenerating)? = nil,
        asyncGenerator: (any AsyncWidgetGenerating)? = nil,
        billing: BillingService? = nil,
        allowance: BuildAllowanceController? = nil
    ) {
        draftID = UUID().uuidString.lowercased()
        widgetID = nil
        savedTurns = 0
        starter = prompt
        initialSize = choice.initialSize
        initialSizes = selectedSizes ?? choice.sizes
        state = WidgetChatState()
        self.prompt = prompt ?? ""
        self.testOptions = testOptions
        shouldFailOnce = testOptions.failOnce
        self.generator = generator ?? Self.sampleGenerator()
        self.asyncGenerator = asyncGenerator ?? Self.liveGenerator(testOptions: testOptions)
        self.billing = billing
        self.allowance = allowance
    }

    init(
        widget: SavedWidget, design: WidgetDesign, size: WidgetSize,
        testOptions: SillUITestOptions,
        generator: (any WidgetGenerating)? = nil,
        asyncGenerator: (any AsyncWidgetGenerating)? = nil,
        billing: BillingService? = nil,
        allowance: BuildAllowanceController? = nil
    ) {
        draftID = UUID().uuidString.lowercased()
        widgetID = widget.id
        savedTurns = widget.chat?.count ?? 0
        state = WidgetChatState(original: design, turns: widget.chat ?? [])
        initialSize = size
        initialSizes = [size]
        prompt = ""
        self.testOptions = testOptions
        shouldFailOnce = testOptions.failOnce
        self.generator = generator ?? Self.sampleGenerator()
        self.asyncGenerator = asyncGenerator ?? Self.liveGenerator(testOptions: testOptions)
        self.billing = billing
        self.allowance = allowance
    }

    /// Continues a chat that was left open when Sill was closed. It starts
    /// nothing: no build, and no live values until the person opens the chat.
    /// A build that was running went on without Sill. `rejoinBuild` waits for it,
    /// and when it is gone it shows up as stopped, with Try again.
    init(
        recovering draft: ChatDraft, testOptions: SillUITestOptions,
        billing: BillingService?, allowance: BuildAllowanceController?
    ) {
        draftID = draft.id
        widgetID = draft.widgetID
        savedTurns = draft.savedTurns
        initialSize = draft.size
        initialSizes = draft.sizes
        var snapshot = draft.chat
        // Older drafts have only one photo slot. Never reuse the photo of
        // an unfinished answer as the original question's attachment.
        if snapshot.question != nil, snapshot.questionPhoto == nil, snapshot.unfinishedTurnID == nil {
            snapshot.questionPhoto = draft.turnPhoto
        }
        state = WidgetChatState(restoring: snapshot)
        prompt = draft.prompt
        self.testOptions = testOptions
        shouldFailOnce = false
        generator = Self.sampleGenerator()
        asyncGenerator = Self.liveGenerator(testOptions: testOptions)
        self.billing = billing
        self.allowance = allowance

        isRecovered = true
        // Photo ids stay even when a file is missing now. It is looked up again
        // when it is needed.
        attachment = draft.attachment
        isAttachmentStored = true
        attachmentThumbnail = Self.storedThumbnail(draft.attachment?.assetID)
        featuredAssetID = draft.turnPhoto?.assetID
        attachedUnreadable = draft.turnPhoto.map { $0.assetID == nil } ?? false
        pictureAssets = draft.pictures
        for (turn, asset) in draft.pictures {
            guard let turnID = UUID(uuidString: turn) else { continue }
            pictures[turnID] = Self.storedThumbnail(asset)
        }
        let reservation = draft.reservation.map { BuildAllowanceReservation(id: $0.id, createdAt: $0.createdAt) }
        if let id = snapshot.buildID, asyncGenerator != nil, let turn = state.rejoin(id) {
            if let reservation { held.start(reservation, attempt: id) }
            rejoining = (turn, id)
            return
        }
        // The build that was running never arrived, so it is not used up.
        // Giving the same one back twice, or after it was counted, does nothing.
        if let named = reservation {
            held = HeldBuild(recovered: BuildAllowanceReservation(id: named.id, createdAt: named.createdAt))
            giveBack()
        }
    }

    /// The build to wait for, until `rejoinBuild` picks it up.
    @ObservationIgnored private var rejoining: (turn: WidgetChatTurn, attempt: UUID)?

    /// Waits for the build that was running when Sill was closed. Called once
    /// the chat can be written to disk, because the widget may land right away.
    func rejoinBuild() {
        guard let (turn, attempt) = rejoining, let asyncGenerator else { return }
        rejoining = nil
        settledLive = currentLive
        buildStarted = nil
        generation = Task { [weak self] in
            await self?.deliverRemote(turn, attempt: attempt, using: asyncGenerator, isRejoining: true)
        }
    }

    /// Photos that finished downloading from another device.
    func reloadPictures() {
        for (turn, asset) in pictureAssets {
            guard let turnID = UUID(uuidString: turn), pictures[turnID] == nil else { continue }
            pictures[turnID] = Self.storedThumbnail(asset)
        }
        if attachmentThumbnail == nil { attachmentThumbnail = Self.storedThumbnail(attachment?.assetID) }
        if attachment != nil, photoProblem != nil { storeAttachment() }
    }

    /// The person looks at this chat again. Its live values load now.
    func reopen() {
        guard isRecovered else { return }
        isRecovered = false
        reloadLive()
    }

    /// The library has it now. Nothing may write the draft again.
    func markSaved() {
        isSaved = true
        cancelPhotoLoad()
        autosave?.close()
    }

    /// A photo that could not be loaded was reported in the chat. Once the
    /// person has left it, that no longer holds the design back.
    func forgetSeenPhotoProblem() {
        if attachment == nil { photoProblem = nil }
    }

    /// The chat is over. Nothing of it may finish later.
    func abandon() {
        cancelPhotoLoad()
        stop()
    }

    /// Picks an unpaid first widget up again after Sill was closed.
    convenience init(
        draft: SillOnboardingDraft, testOptions: SillUITestOptions,
        billing: BillingService?, allowance: BuildAllowanceController?
    ) {
        let choice = WidgetSizeChoice(rawValue: draft.size) ?? .medium
        self.init(choice: choice, prompt: nil, testOptions: testOptions, billing: billing, allowance: allowance)
        state = WidgetChatState(design: draft.design, turns: draft.turns, changes: draft.changes)
        reloadLive()
    }

    /// What to keep of a first widget. Nil while there is no finished one.
    var onboardingDraft: SillOnboardingDraft? {
        guard state.canSave, let design = state.design else { return nil }
        return SillOnboardingDraft(
            design: design, size: state.previewSize(initial: initialSize).rawValue,
            turns: completedTurns, changes: changes
        )
    }

    private static func sampleGenerator() -> SampleGenerationService {
        SampleGenerationService(sampleProvider: { kind in
            ExampleLibrary.design(kind: kind)
        })
    }

    /// This device's session on Sill's server. Set once at launch, and read
    /// only when a request goes out.
    static var account: AccountService?

    /// The personal bridge when a DEBUG or TestFlight build has one, otherwise
    /// Sill's server. App Store builds never see the bridge URL, so a leftover
    /// value in Config.xcconfig cannot ship a personal endpoint to the public.
    /// UI tests, and DEBUG builds without a bridge, run the samples.
    private static func liveGenerator(testOptions: SillUITestOptions) -> (any AsyncWidgetGenerating)? {
        #if DEBUG
        if testOptions.enabled && ProcessInfo.processInfo.arguments.contains("-sill-ui-stream") {
            return SillUITestStream(samples: sampleGenerator())
        }
        #endif
        guard !testOptions.enabled else { return nil }
        let config = try? AppConfig.load()
        #if DEBUG || SILL_TESTFLIGHT
        if let baseURL = BridgeSettings.effectiveURL(configured: config?.generationBaseURL) {
            return LocalBridgeGenerationService(
                baseURL: baseURL,
                token: BridgeSettings.effectiveToken(configured: config?.generationBridgeToken ?? ""),
                model: BridgeSettings.model
            ) { designData, renderSizes, web in
                await renderForReview(designData: designData, sizes: renderSizes, web: web)
            }
        }
        #endif
        #if DEBUG
        return nil
        #else
        guard let config else { return nil }
        return LocalBridgeGenerationService(
            functionsURL: config.supabaseURL.appendingPathComponent("functions/v1"),
            apiKey: config.supabaseAnonKey,
            accessToken: { @MainActor in
                guard let account else { throw HostedGenerationError.unreachable }
                return try await account.accessToken()
            }
        ) { designData, renderSizes, web in
            await renderForReview(designData: designData, sizes: renderSizes, web: web)
        }
        #endif
    }

    /// Renders one design in both appearances for every requested size, the
    /// same snapshot the library previews use, so vision revision sees the
    /// real SwiftUI output.
    @MainActor
    private static func renderForReview(
        designData: Data, sizes: [WidgetSize], web: [String: JSONValue]?
    ) async -> [RemoteRenderImage] {
        guard let design = try? JSONDecoder().decode(WidgetDesign.self, from: designData) else { return [] }
        // These pictures leave the phone: public data and examples only.
        let live = await DraftLiveValues.loadPublic(design.bindings)
        let picture = webPicture
        var images: [RemoteRenderImage] = []
        var previews: [RemoteRenderImage] = []
        var drewAccessories = false
        for widgetSize in sizes where design.layout(for: widgetSize) != nil {
            var lightPNG: Data?
            for dark in [false, true] {
                let view = WidgetView(
                    design: design,
                    size: widgetSize,
                    weather: live.weather,
                    health: PhoneValues.exampleHealth,
                    web: web ?? live.web,
                    phone: PhoneValues.example(),
                    colorScheme: dark ? .dark : .light,
                    imageResolver: { ref in
                        ref == WidgetDesign.attachedRef ? picture.map { Image(uiImage: $0) } : nil
                    }
                )
                let renderer = ImageRenderer(content: view
                    .frame(width: widgetSize.referenceWidth, height: widgetSize.referenceHeight))
                renderer.scale = 2
                guard let png = renderer.uiImage?.pngData() else { continue }
                images.append(RemoteRenderImage(size: widgetSize, dark: dark, data: png))
                if !dark { lightPNG = png }

                // The reviewer can replace a duplicate appearance with a
                // simulation. Never pay for or replace a distinct appearance.
                if dark, let lightPNG, png == lightPNG {
                    let tint = ImageRenderer(content: view.previewTinted(true)
                        .frame(width: widgetSize.referenceWidth, height: widgetSize.referenceHeight))
                    tint.scale = 1
                    if let png = tint.uiImage?.pngData() {
                        previews.append(RemoteRenderImage(size: widgetSize, dark: true, data: png, preview: .tinted))
                    }
                    if !drewAccessories {
                        drewAccessories = true
                        let strip = ImageRenderer(content: view.accessoryPreviews)
                        strip.scale = 2
                        if let png = strip.uiImage?.pngData() {
                            previews.append(RemoteRenderImage(size: widgetSize, dark: true, data: png, preview: .accessories))
                        }
                    }
                }
            }
        }
        return images + previews
    }

    var canUndo: Bool { state.canUndo }

    // MARK: Composer attachment

    /// Brings a picked photo into the composer. The chat owns the load, not its
    /// screen, so going back does not lose it. `read` throws when the photo
    /// could not be fetched; nil means it is no picture Sill can open. With
    /// `allowsNameOnly` such a file is attached by its name.
    func loadPhoto(name: String, allowsNameOnly: Bool = false, read: @escaping @Sendable () async throws -> Data?) {
        guard !isKyotoTrial else { return }
        cancelPhotoLoad()
        photoProblem = nil
        let id = photoLoadID
        photoLoad = Task { [weak self] in
            let result: Result<Data?, Error>
            do { result = .success(try await read()) } catch { result = .failure(error) }
            // A newer pick, a cancel or the end of the chat came first.
            guard let self, photoLoadID == id else { return }
            photoLoad = nil
            switch result {
            case .success(let jpeg): attach(name: name, jpeg: jpeg, allowsNameOnly: allowsNameOnly)
            case .failure: refusePhoto("This photo couldn't be loaded. Try picking it again.")
            }
        }
    }

    /// The number moves on, so a load that ignores cancellation cannot land.
    func cancelPhotoLoad() {
        photoLoadID += 1
        photoLoad?.cancel()
        photoLoad = nil
    }

    /// Holds a picked photo until it is sent. It is stored at once, so it
    /// survives a relaunch. An unusable one leaves the photo before it alone.
    private func attach(name: String, jpeg: Data?, allowsNameOnly: Bool) {
        let refusal = PhotoReplacement.replace(
            attachment, name: name, jpeg: jpeg, allowsNameOnly: allowsNameOnly,
            assets: sillPhotoStore(appGroup: Bundle.main.appGroupID)
        ) { picked in
            clearAttachment()
            attachment = picked.attachment
            attachmentJPEG = picked.jpeg
            attachmentThumbnail = picked.jpeg.flatMap { Self.thumbnail($0) }
            isAttachmentStored = picked.isStored
            // Tries once more, and says why when it does not work.
            if !picked.isStored { storeAttachment() }
            autosave?.flush()
            // Never says the earlier file may go: iCloud can give two chats the
            // same photo. The next publish removes it once nothing uses it.
            return false
        }
        switch refusal {
        case nil: break
        case .unreadable?: refusePhoto("Sill couldn't open this photo. Try another one.")
        case .notStored?: refusePhoto("This photo couldn't be stored on your iPhone. Free up some space and pick it again.")
        }
    }

    private func refusePhoto(_ reason: String) {
        isEarlierPhoto = attachment != nil
        photoProblem = isEarlierPhoto ? "\(reason) Your earlier photo is still attached." : reason
    }

    func removeAttachment() {
        guard attachment != nil else { return }
        clearAttachment()
        // The file stays: another chat may use the same photo. The next publish
        // removes it once nothing does.
        autosave?.flush()
    }

    /// Makes sure the picked photo is on disk. When it is not, the photo stays
    /// in the composer and `photoProblem` says why.
    @discardableResult
    func storeAttachment() -> Bool {
        // Why a newer pick failed stays until the person sends or picks again.
        if !isEarlierPhoto { photoProblem = nil }
        guard let id = attachment?.assetID else {
            isAttachmentStored = attachment != nil
            return true
        }
        let assets = sillPhotoStore(appGroup: Bundle.main.appGroupID)
        if isAttachmentStored, assets?.readAsset(id: id) != nil { return true }
        guard let attachmentJPEG else {
            photoProblem = "This photo isn't on this device. If you added it on another one, try again in a moment. Or remove it, or pick it again."
            return false
        }
        do {
            guard let assets else { throw SharedStoreError.writeFailed }
            try assets.writeAsset(id: id, jpeg: attachmentJPEG)
            isAttachmentStored = true
            return true
        } catch {
            isAttachmentStored = false
            photoProblem = "This photo couldn't be stored on your iPhone. Free up some space and send again, or remove the photo."
            return false
        }
    }

    private func clearAttachment() {
        attachment = nil
        attachmentJPEG = nil
        attachmentThumbnail = nil
        isAttachmentStored = false
        photoProblem = nil
        isEarlierPhoto = false
    }

    /// Sends what is in the composer, with the photo if there is one. After a
    /// failed replacement it asks first; `withEarlierPhoto` is the answer.
    func sendComposer(withEarlierPhoto: Bool = false) {
        // The photo on hand may be the one that is being replaced.
        guard !isPhotoLoading else { return }
        guard withEarlierPhoto || !isEarlierPhoto else {
            isAskingToSendEarlierPhoto = true
            return
        }
        isEarlierPhoto = false
        photoProblem = nil
        guard let waiting = attachment else {
            send()
            return
        }
        guard storeAttachment() else { return }
        let earlier = (id: featuredAssetID, unreadable: attachedUnreadable)
        let waitingJPEG = attachmentJPEG
        let waitingThumbnail = attachmentThumbnail
        if prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            prompt = "Make a widget from \(waiting.name)"
        }
        featuredAssetID = waiting.assetID
        attachedUnreadable = waiting.assetID == nil
        attachedThumbnail = waitingThumbnail
        clearAttachment()
        // A refused send leaves the photo in the composer, including when
        // onboarding opens the paywall or cannot check the build allowance.
        if !send(attaching: waiting) {
            attachment = waiting
            attachmentJPEG = waitingJPEG
            attachmentThumbnail = waitingThumbnail
            isAttachmentStored = true
            attachedThumbnail = nil
            restoreTurnPhoto(earlier)
        }
    }

    /// Nothing was sent, so Try again still needs the photo of its turn.
    private func restoreTurnPhoto(_ earlier: (id: String?, unreadable: Bool)) {
        let hasTurn = state.keepsTurnPhoto
        featuredAssetID = hasTurn ? earlier.id : nil
        attachedUnreadable = hasTurn && earlier.unreadable
    }

    /// Sends a sentence the person tapped. What they typed or attached stays in
    /// the composer.
    func sendTapped(_ sentence: String) {
        let typed = hasTyped ? prompt : nil
        prompt = sentence
        send()
        guard let typed else { return }
        prompt = typed
        autosave?.flush()
    }

    /// Continue only the request that opened the paywall. Tapping a suggestion
    /// leaves an unrelated attachment in the composer.
    func sendAfterPlan() {
        onNeedsPlan = nil
        guard let change = changeAfterPlan else { return }
        changeAfterPlan = nil
        if let photo = change.photo {
            guard attachment == photo, prompt == change.sentence else { return }
            sendComposer()
        } else if prompt == change.sentence {
            send()
        } else {
            sendTapped(change.sentence)
        }
    }

    private static func storedThumbnail(_ id: String?) -> UIImage? {
        guard let id, let jpeg = sillPhotoStore(appGroup: Bundle.main.appGroupID)?.readAsset(id: id) else { return nil }
        return thumbnail(jpeg)
    }

    /// One bounded decode, shrunk to at most 112px, so a chat never holds a
    /// full-size decoded bitmap.
    private static func thumbnail(_ jpeg: Data) -> UIImage? {
        guard let image = UIImage(data: jpeg) else { return nil }
        let maxSide: CGFloat = 112
        let longest = max(image.size.width, image.size.height)
        guard longest > maxSide else { return image }
        let scale = maxSide / longest
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        return UIGraphicsImageRenderer(size: size).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    /// False when nothing was sent and an attached photo was not used.
    @discardableResult
    func send(attaching photo: ChatDraft.Attachment? = nil) -> Bool {
        guard previewRevision == nil else { return false }
        if state.canUndo && WidgetChatState.isUndo(prompt) { rememberCurrentDesign() }
        if state.undo(prompt) {
            latestDesignTurn = state.turns.last?.id
            // A failed turn went away too, so its photo may not stay behind.
            featuredAssetID = nil
            attachedUnreadable = false
            prompt = ""
            buildSeconds = nil
            restoreLive(DraftLiveValues())
            return false
        }
        guard !state.isGenerating, !held.isRunning else { return false }
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        if WidgetChatState.requestsLockScreen(trimmed) {
            showsHomeScreenOnly = true
            return false
        }
        // An answer to a question still belongs to a change that was allowed.
        if let onNeedsPlan, state.question == nil,
           FirstRunRules.changeNeedsPlan(changes: state.changes, isPremium: billing?.isPremium ?? false) {
            changeAfterPlan = (prompt, photo)
            if billing != nil { Telemetry.capture(SillEvent.buildBlocked) }
            onNeedsPlan()
            return false
        }
        let reservation: BuildAllowanceReservation?
        switch reserveAllowance(for: isEditing ? .change : .create) {
        case .blocked:
            if billing != nil { Telemetry.capture(SillEvent.buildBlocked) }
            return false
        case .allowed(let value):
            reservation = value
        }
        let replacingPhoto = state.shouldRestoreQuestionPhoto(hasNewAttachment: photo != nil)
        guard let turn = state.send(prompt) else {
            giveBack(unused: reservation)
            return false
        }
        // A new sentence replaces the failed answer, even for a tapped option.
        // A refused send or Try again still needs that answer's own photo.
        if replacingPhoto { restoreQuestionPhoto() }
        prompt = ""
        starter = nil
        generate(turn, holding: reservation)
        return true
    }

    func retry() {
        guard !state.isGenerating, !held.isRunning,
              state.errorMessage != nil, state.inFlightTurnID != nil else { return }
        if let failed = state.turns.last, WidgetChatState.requestsLockScreen(failed.prompt) {
            showsHomeScreenOnly = true
            return
        }
        let reservation: BuildAllowanceReservation?
        switch reserveAllowance(for: isEditing ? .change : .create) {
        case .blocked:
            if billing != nil { Telemetry.capture(SillEvent.buildBlocked) }
            return
        case .allowed(let value):
            reservation = value
        }
        guard let turn = state.retry() else {
            giveBack(unused: reservation)
            return
        }
        if billing != nil { Telemetry.capture(SillEvent.buildRetried) }
        generate(turn, holding: reservation)
    }

    /// Puts the failed sentence back in the composer. When something unsent is
    /// there already, it asks first. `replacing` is the answer to that.
    func editFailedPrompt(replacing: Bool = false) {
        guard state.errorMessage != nil else { return }
        guard replacing || !hasUnsent else {
            isAskingToReplace = true
            return
        }
        if let sentence = state.editFailedPrompt() { prompt = sentence }
        restoreQuestionPhoto()
        // A waiting photo was meant for the message that was replaced.
        cancelPhotoLoad()
        removeAttachment()
    }

    /// Stops at once. The sentence goes back to the composer, unless something
    /// unsent is there. Then it stays in the chat with its photo and Try again.
    func stop() {
        guard state.isGenerating else { return }
        if billing != nil { Telemetry.capture(SillEvent.buildStopped) }
        generation?.cancel()
        generation = nil
        giveBack()
        if hasUnsent {
            state.stopKeepingTurn()
            restoreLive(settledLive)
            return
        }
        if let sentence = state.stop() { prompt = sentence }
        restoreQuestionPhoto()
        restoreLive(settledLive)
    }

    private func restoreQuestionPhoto() {
        // Only the original question's photo goes to a replacement answer.
        featuredAssetID = state.questionPhoto?.assetID
        attachedUnreadable = state.questionPhoto.map { $0.assetID == nil } ?? false
    }

    private func fail(_ message: String) {
        guard state.failActiveBuild(message) else { return }
        if billing != nil { Telemetry.capture(SillEvent.buildFailed) }
        restoreLive(settledLive)
    }

    /// Stop, failure, a question and undo bring an earlier design back. The
    /// values on hand belong to the one that went away, so they may not stay
    /// or be saved. `values` are the earlier design's own, if still known.
    private func restoreLive(_ values: DraftLiveValues) {
        liveTask?.cancel()
        draftWeb = nil
        liveBindings = design?.bindings
        currentLive = values
        isLoadingLive = false
        reloadLive()
    }

    // MARK: Builds and changes allowance

    private enum AllowanceStart {
        case allowed(BuildAllowanceReservation?)
        case blocked
    }

    /// Refresh the quiet usage/warning state shown in the composer. Free
    /// accounts are reported as not enforced, so their flow is unchanged.
    func refreshAllowance() {
        guard let allowance, let billing else { return }
        allowance.refresh(billing: billing)
    }

    /// Only an unsaved onboarding preview may generate without a plan.
    /// send() checks the change limit before admitting a new turn.
    private var canGenerate: Bool {
        if onNeedsPlan != nil && !isSaved { return true }
        return testOptions.bypassSubscriptionForUITests || isOnboardingSimulation || billing?.isPremium == true
    }

    private func reserveAllowance(for action: BuildAllowanceAction) -> AllowanceStart {
        guard canGenerate else { return .blocked }
        guard let allowance, let billing else { return .allowed(nil) }
        if held.owesRefund {
            // First give back what is still held, so a retry never counts twice.
            giveBack()
            if held.owesRefund { return .blocked }
        }
        guard let decision = allowance.reserve(action: action, billing: billing) else { return .blocked }
        switch decision {
        case .allowed(let reservation): return .allowed(reservation)
        case .denied, .throttled: return .blocked
        }
    }

    /// Nothing was sent after all.
    private func giveBack(unused reservation: BuildAllowanceReservation?) {
        guard let reservation else { return }
        held.start(reservation, attempt: UUID())
        giveBack()
    }

    /// Gives the held build back, or only the one of `attempt`.
    private func giveBack(attempt: UUID? = nil) {
        guard let allowance, let billing else { return }
        held.giveBack(attempt: attempt) { allowance.refund($0, billing: billing) }
    }

    /// Ends the build of a design that landed. Onboarding keeps its own draft.
    private func settleLanded(for attempt: UUID) {
        if presentation?.attempt == attempt { presentation?.committedAt = .now }
        if billing != nil {
            Telemetry.capture(SillEvent.buildApplied)
            if let buildStarted {
                Telemetry.capture(SillMetric.applied(seconds: Int(Date.now.timeIntervalSince(buildStarted))))
            }
        }
        // First, while the draft still names the held build.
        let isStored = autosave?.flush() ?? true
        guard let allowance, let billing else { return }
        held.land(
            attempt: attempt, isStored: isStored,
            commit: { allowance.commit($0, billing: billing) },
            refund: { allowance.refund($0, billing: billing) }
        )
    }

    private func settleRefund(for attempt: UUID) { giveBack(attempt: attempt) }

    /// Every callback of this build carries its attempt. The turn keeps its id
    /// when it is tried again, so the turn alone cannot tell a late one apart.
    private func generate(_ turn: WidgetChatTurn, holding reservation: BuildAllowanceReservation?) {
        rememberCurrentDesign()
        warnedInThisChat = nil
        hasPartialDesign = false
        settledLive = currentLive
        if let attachedThumbnail {
            pictures[turn.id] = attachedThumbnail
            pictureAssets[turn.id.uuidString] = featuredAssetID
        }
        attachedThumbnail = nil
        guard let attempt = state.begin(turn) else {
            giveBack(unused: reservation)
            return
        }
        if let reservation { held.start(reservation, attempt: attempt) }
        // On disk before the request goes out, together with the build it holds.
        autosave?.flush()
        if billing != nil {
            Telemetry.capture(SillEvent.buildStarted)
            let choice: SillMetric.Size = sizes == WidgetSize.standard || sizes.count == WidgetSize.allCases.count
                ? .all : SillMetric.Size(rawValue: size.rawValue) ?? .medium
            Telemetry.capture(SillMetric.build(size: choice, editing: isEditing))
        }
        beginPresentation(attempt, turn: turn.id)
        buildStarted = .now
        buildSeconds = nil
        draftWeb = nil
        generation = Task { [weak self] in
            let awake = self?.isKyotoTrial == true ? nil : BuildStayAwake { [weak self] in
                self?.steps.last { $0.status == .running }?.label ?? "Working"
            }
            defer { awake?.end() }
            guard let self else { return }
            do {
                if testOptions.holdGeneration {
                    try await Task.sleep(for: .seconds(3600))
                } else if testOptions.slowGeneration {
                    try await Task.sleep(for: .seconds(20))
                }
                try Task.checkCancellation()
                if !canGenerate {
                    stop()
                    return
                }
                if let asyncGenerator {
                    await deliverRemote(turn, attempt: attempt, using: asyncGenerator)
                } else {
                    await deliver(turn, attempt: attempt)
                }
            } catch {
                settleRefund(for: attempt)
            }
        }
    }

    /// Live bridge path: stream the reply, show checker-passing partials,
    /// and land the design when `done` arrives. The failure switches from
    /// UI tests apply here too so retry and stop stay exercised.
    private func deliverRemote(
        _ turn: WidgetChatTurn, attempt: UUID, using service: any AsyncWidgetGenerating,
        isRejoining: Bool = false
    ) async {
        guard state.isCurrent(attempt) else { return }
        if shouldFailOnce {
            shouldFailOnce = false
            fail(ChatCompletion.interruptedMessage)
            settleRefund(for: attempt)
            generation = nil
            return
        }

        guard var request = state.lastRequest else { return }
        pendingWebPicture = nil
        if !isKyotoTrial { Self.webPicture = nil }
        let target = editingSize(for: request)
        if let target {
            let instruction = "\nEdit only the \(target.title) layout. Keep the other sizes and shared resources unchanged."
            if request.prompt.count + instruction.count <= 500 {
                request = ChatRequest(
                    prompt: request.prompt + instruction, answers: request.answers, earlier: request.earlier
                )
            }
        }
        request.picture = attachedPicture()
        request.buildID = attempt
        if onNeedsPlan != nil && !isSaved && !isOnboardingSimulation && billing?.isPremium != true {
            request.onboardingPreview = true
        }
        let existing = state.design
        let requestedSizes = sizes
        do {
            let onEvent: @Sendable (RemoteGenerationEvent) async -> Void = { [weak self] event in
                if case .picture(let url, _) = event {
                    await self?.keepWebPicture(url, for: attempt)
                    return
                }
                // The bridge calls this from its URLSession task; state is
                // main-actor isolated, so hop before touching it.
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    guard self.state.isCurrent(attempt) else { return }
                    self.state.note(event)
                    switch event {
                    case .partial(let data):
                        if var design = try? JSONDecoder().decode(WidgetDesign.self, from: data) {
                            if let id = self.pictureID { design = design.placingAttachment(assetID: id) }
                            design = self.keepingOtherSizes(design, existing: existing, target: target)
                            self.state.setPartialDesign(design)
                            self.hasPartialDesign = true
                            self.refreshLive(for: design)
                        }
                    case .renderRequest(_, _, _, let web?), .values(let web):
                        self.draftWeb = web
                        self.currentLive.web = web
                    // The bridge also throws its terminal error after streaming it.
                    // Let the catch block settle the attempt before offering Retry.
                    default:
                        break
                    }
                }
            }
            let result = isRejoining
                ? try await service.resume(request: request, existing: existing, onEvent: onEvent)
                : try await service.generate(request: request, sizes: requestedSizes, existing: existing, onEvent: onEvent)
            guard state.isCurrent(attempt) else {
                settleRefund(for: attempt)
                return
            }
            var design = result.design
            if let id = pictureID { design = design.placingAttachment(assetID: id) }
            design = keepingOtherSizes(design, existing: existing, target: target)
            featuredAssetID = nil
            attachedUnreadable = false
            buildSeconds = buildStarted.map { max(1, Int(Date.now.timeIntervalSince($0))) }
            let applied = state.complete(turn.id, result: .init(design: design, reply: result.reply))
            latestDesignTurn = turn.id
            #if SILL_TESTFLIGHT
            if isKyotoTrial, existing == nil { prompt = KyotoTrial.edit }
            #endif
            pendingWebPicture = nil
            refreshLive(for: design, force: true)
            if applied {
                settleLanded(for: attempt)
            } else {
                if billing != nil { Telemetry.capture(SillEvent.buildUnchanged) }
                settleRefund(for: attempt)
            }
            generation = nil
        } catch let question as ChatQuestion {
            settleRefund(for: attempt)
            guard state.isCurrent(attempt) else { return }
            let photo: ChatDraft.Attachment? = featuredAssetID != nil || attachedUnreadable
                ? .init(name: "Photo", assetID: featuredAssetID) : nil
            state.ask(turn.id, question, photo: photo)
            if billing != nil { Telemetry.capture(SillEvent.buildQuestion) }
            restoreLive(settledLive)
            generation = nil
        } catch is CancellationError {
            settleRefund(for: attempt)
            return
        } catch {
            settleRefund(for: attempt)
            guard state.isCurrent(attempt) else { return }
            fail(error.localizedDescription)
            generation = nil
        }
    }

    /// What goes where the design says "attached".
    private var pictureID: String? { webPictureID ?? featuredAssetID }

    /// Downloads a picture once and keeps it like an attached photo, so the
    /// widget never needs the network to show it.
    private func keepWebPicture(_ url: URL, for attempt: UUID) async {
        guard state.isCurrent(attempt) else { return }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("Mozilla/5.0 (compatible; widget-client/1.0)", forHTTPHeaderField: "User-Agent")
        guard let (file, response) = try? await URLSession.shared.download(for: request) else { return }
        defer { try? FileManager.default.removeItem(at: file) }
        let bytes = (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? .max
        guard (response as? HTTPURLResponse)?.statusCode == 200, bytes <= 12_000_000,
              let jpeg = await Task.detached(operation: { PhotoEncoding.downsampledJPEG(fromURL: file, maxSide: 1200) }).value,
              state.isCurrent(attempt)
        else { return }
        let id = UUID().uuidString.lowercased()
        guard (try? sillPhotoStore(appGroup: Bundle.main.appGroupID)?.writeAsset(id: id, jpeg: jpeg)) != nil else { return }
        pendingWebPicture = PendingChatPhoto(id: id)
        Self.webPicture = UIImage(data: jpeg)
    }

    /// Colors and shape only: the photo stays on the phone.
    private func attachedPicture() -> ChatPicture? {
        if let featuredAssetID {
            guard let jpeg = sillPhotoStore(appGroup: Bundle.main.appGroupID)?.readAsset(id: featuredAssetID) else {
                return ChatPicture(colors: [], shape: "")
            }
            if let found = PhotoColors.main(of: jpeg) {
                return ChatPicture(colors: found.colors, shape: found.shape)
            }
        }
        return attachedUnreadable ? ChatPicture(colors: [], shape: "") : nil
    }

    /// What the phone knows for this design: read just now, or last saved.
    var phoneValues: PhoneValues {
        live.phone ?? widgetID.map { PhoneValues.saved(id: $0) } ?? PhoneValues()
    }

    /// Live values, or what the widget being edited last stored.
    var shownWeather: WeatherData? { live.weather ?? savedWeather }
    var shownHealth: HealthData? { live.health ?? savedHealth }
    var shownWeb: [String: JSONValue]? { live.web ?? savedWeb }

    private var savedWeather: WeatherData? {
        widgetID.flatMap {
            WeatherSnapshotStore(appGroup: Bundle.main.appGroupID)?.read(id: $0)?.values?.weatherData
        }
    }
    private var savedHealth: HealthData? {
        widgetID.flatMap {
            HealthSnapshotStore(appGroup: Bundle.main.appGroupID)?.read(id: $0)?.healthData(at: .now, calendar: .current)
        }
    }
    private var savedWeb: [String: JSONValue]? {
        widgetID.flatMap {
            WebSnapshotStore(appGroup: Bundle.main.appGroupID)?.read(id: $0)?.values?.widgetCoreFields
        }
    }

    /// What a tile shows in the chat. Nil selects the current design. An edit can start before its
    /// values were read, so gaps fill from the same source or the last save.
    /// For display only: `Revision.live` stays as read, because saving an
    /// earlier version stores those values as new.
    func shownLive(for revision: Revision?) -> DraftLiveValues {
        let same = revision == nil || revision?.design.bindings == state.design?.bindings
            ? currentLive : DraftLiveValues()
        return DraftLiveValues(
            weather: revision?.live.weather ?? same.weather ?? savedWeather,
            web: revision?.live.web ?? same.web ?? savedWeb,
            health: revision?.live.health ?? same.health ?? savedHealth,
            phone: revision?.live.phone ?? same.phone ?? widgetID.map { PhoneValues.saved(id: $0) }
        )
    }
    var shownState: WidgetInteractionState? {
        widgetID.flatMap { WidgetStateStore(appGroup: Bundle.main.appGroupID)?.read(id: $0) }
    }

    /// Reads the sources again, for example after access was allowed.
    func reloadLive() {
        guard let design = state.design else { return }
        refreshLive(for: design, force: true)
    }

    /// Loads real values when the design's sources change. `force` also
    /// retries a source that was not ready while the design was streaming.
    private func refreshLive(for design: WidgetDesign, force: Bool = false) {
        guard !isKyotoTrial else { return }
        guard force || design.bindings != liveBindings else { return }
        let sameSource = design.bindings == liveBindings
        liveBindings = design.bindings
        liveTask?.cancel()
        if !sameSource { currentLive = DraftLiveValues(web: draftWeb) }
        guard design.bindings != nil else {
            isLoadingLive = false
            return
        }
        isLoadingLive = true
        liveTask = Task { [weak self] in
            let loaded = await DraftLiveValues.load(design.bindings)
            guard let self, !Task.isCancelled else { return }
            currentLive = DraftLiveValues(
                weather: loaded.weather ?? currentLive.weather, web: loaded.web ?? currentLive.web,
                health: loaded.health ?? currentLive.health, phone: loaded.phone
            )
            isLoadingLive = false
        }
    }

    /// Streams the reply word by word, then lands the design. Until the
    /// design lands the previous design stays on screen, and saving stays
    /// off because `isGenerating` is still true.
    private func deliver(_ turn: WidgetChatTurn, attempt: UUID) async {
        guard state.isCurrent(attempt) else { return }
        if shouldFailOnce {
            shouldFailOnce = false
            fail(ChatCompletion.interruptedMessage)
            settleRefund(for: attempt)
            generation = nil
            return
        }

        guard var result = generator.generate(
            prompt: turn.prompt, sizes: sizes, existing: state.design,
            now: .now, calendar: .current
        ) else {
            fail(ChatCompletion.missingSampleMessage)
            settleRefund(for: attempt)
            generation = nil
            return
        }

        // Capture the pending photo now, but clear it only after the
        // design lands. A failure, stop, or superseded turn before
        // `complete` keeps the id for retry; a newer send may have
        // replaced it meanwhile, and that newer id must survive.
        let pendingAssetID = featuredAssetID
        if let pendingAssetID {
            result = SampleWidgetGeneration.Result(
                design: result.design.featuringPhoto(assetID: pendingAssetID),
                reply: result.reply
            )
        }

        var streamed = ""
        for word in result.reply.split(separator: " ") {
            streamed = streamed.isEmpty ? String(word) : "\(streamed) \(word)"
            guard state.isCurrent(attempt) else {
                settleRefund(for: attempt)
                return
            }
            state.setStreamingReply(streamed, to: turn.id)
            do {
                try await Task.sleep(for: .milliseconds(35))
                try Task.checkCancellation()
            } catch {
                settleRefund(for: attempt)
                return
            }
        }

        guard state.isCurrent(attempt) else {
            settleRefund(for: attempt)
            return
        }
        let target = state.lastRequest.flatMap { editingSize(for: $0) }
        let finished = keepingOtherSizes(result.design, existing: state.design, target: target)
        let applied = state.complete(turn.id, result: .init(design: finished, reply: result.reply))
        latestDesignTurn = turn.id
        if applied {
            settleLanded(for: attempt)
        } else {
            if billing != nil { Telemetry.capture(SillEvent.buildUnchanged) }
            settleRefund(for: attempt)
        }
        if featuredAssetID == pendingAssetID {
            featuredAssetID = nil
        }
        generation = nil
    }
}

struct SillUITestOptions {
    let enabled: Bool
    let bypassSubscriptionForUITests: Bool
    let keepLibrary: Bool
    let failOnce: Bool
    let slowGeneration: Bool
    /// A build never finishes by itself, so a test can stop or close it.
    let holdGeneration: Bool
    /// The Photos row starts a load that never ends, without the system picker.
    let holdPhoto: Bool
    /// The Photos row attaches a sample photo first and an unreadable one after it.
    let spoilSecondPhoto: Bool
    /// The library cannot be read until the person taps Try again.
    let failLoad: Bool
    /// Force Reduce Transparency on for UI tests. `simctl ui` has no
    /// reduce-transparency option on current runtimes, so the override
    /// is applied at the app level via the environment (TemplateApp).
    let reduceTransparency: Bool
    /// Force Reduce Motion on for UI tests, same mechanism as above.
    let reduceMotion: Bool
    /// Present first-run onboarding even under `-sill-ui-testing`. Used by the
    /// onboarding flow test; every other UI test keeps the old library entry.
    let forceOnboarding: Bool

    init(arguments: [String] = ProcessInfo.processInfo.arguments) {
        #if DEBUG
        enabled = arguments.contains("-sill-ui-testing")
        #else
        enabled = false
        #endif
        keepLibrary = enabled && arguments.contains("-sill-ui-keep-library")
        bypassSubscriptionForUITests = enabled && !arguments.contains("-sill-ui-require-subscription")
        failOnce = enabled && arguments.contains("-sill-ui-fail-once")
        slowGeneration = enabled && arguments.contains("-sill-ui-slow-generation")
        holdGeneration = enabled && arguments.contains("-sill-ui-hold-generation")
        holdPhoto = enabled && arguments.contains("-sill-ui-hold-photo")
        spoilSecondPhoto = enabled && arguments.contains("-sill-ui-spoil-second-photo")
        failLoad = enabled && arguments.contains("-sill-ui-fail-load")
        reduceTransparency = enabled && arguments.contains("-sill-ui-reduce-transparency")
        reduceMotion = enabled && arguments.contains("-sill-ui-reduce-motion")
        forceOnboarding = enabled && arguments.contains("-sill-ui-onboarding")
    }
}

/// Test-only overrides: set true only under `-sill-ui-reduce-*` flags, else passthrough.
/// VERIFY: uses private writable `\._accessibilityReduce*` keypaths (public ones are read-only).
/// DEBUG-only in body so no private symbols ship in release.
struct AccessibilityOverrides: ViewModifier {
    let reduceTransparency: Bool
    let reduceMotion: Bool

    func body(content: Content) -> some View {
#if DEBUG
        if reduceTransparency && reduceMotion {
            content
                .environment(\._accessibilityReduceTransparency, true)
                .environment(\._accessibilityReduceMotion, true)
        } else if reduceTransparency {
            content
                .environment(\._accessibilityReduceTransparency, true)
        } else if reduceMotion {
            content
                .environment(\._accessibilityReduceMotion, true)
        } else {
            content
        }
#else
        content
#endif
    }
}

#if SILL_TESTFLIGHT
extension SillChatSession {
    // Keep this session out of the root's chats, drafts and onboarding store.
    static func kyotoTrial() -> SillChatSession {
        let session = SillChatSession(
            choice: .medium, prompt: KyotoTrial.prompt, testOptions: SillUITestOptions(arguments: []),
            asyncGenerator: KyotoTrial(), billing: nil, allowance: nil
        )
        session.isOnboardingSimulation = true
        return session
    }
}

private struct KyotoTrial: AsyncWidgetGenerating {
    static let prompt = "Count down the days until my trip to Kyoto on January 4."
    static let edit = "Warmer"

    enum Failure: LocalizedError {
        case unavailable
        var errorDescription: String? { "Kyoto sample unavailable. Exit the simulation and try again." }
    }

    func generate(
        request: ChatRequest, sizes: [WidgetSize], existing: WidgetDesign?,
        onEvent: @escaping @Sendable (RemoteGenerationEvent) async -> Void
    ) async throws -> SampleWidgetGeneration.Result {
        guard request.picture == nil, sizes == [.medium] else { throw Failure.unavailable }
        let result: SampleWidgetGeneration.Result
        if let existing {
            guard request.prompt == Self.edit else { throw Failure.unavailable }
            result = SampleWidgetGeneration.refine(existing, prompt: request.prompt)
        } else {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = .current
            guard request.prompt == Self.prompt,
                  var design = ExampleLibrary.design(kind: .countdown),
                  let layout = design.layouts[.medium],
                  let target = calendar.nextDate(
                      after: .now, matching: DateComponents(month: 1, day: 4, hour: 9, minute: 0, second: 0),
                      matchingPolicy: .nextTime
                  ) else { throw Failure.unavailable }
            design.layouts = [.medium: layout]
            guard design.referencedAssetIDs.isEmpty, !design.containsButton,
                  design.pen == nil, design.art == nil else { throw Failure.unavailable }
            var bindings = Bindings()
            bindings.countdown = CountdownBinding(target: ISO8601DateFormatter().string(from: target))
            design.bindings = bindings
            result = .init(design: design, reply: "Here's your countdown to Kyoto.")
        }

        try Task.checkCancellation()
        await onEvent(.step(id: "design", label: "Designing the widget", status: .running))
        try await Task.sleep(for: .milliseconds(existing == nil ? 1100 : 720))
        let encoder = JSONEncoder()
        // Hold the old palette until commit, like the app's focused revision stream.
        let partial = try encoder.encode(existing ?? result.design)
        let final = try encoder.encode(result.design)
        try Task.checkCancellation()
        await onEvent(.partial(partial))
        await onEvent(.revise(images: 0))
        try await Task.sleep(for: .milliseconds(existing == nil ? 1050 : 880))
        try Task.checkCancellation()
        await onEvent(.done(design: final, ok: true))
        return result
    }
}
#endif
