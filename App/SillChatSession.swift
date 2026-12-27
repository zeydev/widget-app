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
    let draftID = UUID()
    let widgetID: String?
    let size: WidgetSize
    private let sizes: [WidgetSize]
    private let testOptions: SillUITestOptions
    private let generator: any WidgetGenerating
    private let asyncGenerator: (any AsyncWidgetGenerating)?
    private let billing: BillingService?
    private let allowance: BuildAllowanceController?
    @ObservationIgnored private var shouldFailOnce: Bool
    @ObservationIgnored private var generation: Task<Void, Never>?
    @ObservationIgnored private var pendingReservation: PendingReservation?
    @ObservationIgnored private var turnBaseline: TurnBaseline?
    private(set) var allowanceStatus: BuildAllowanceStatus?
    private(set) var allowanceBlockMessage: String?
    /// Asset id of the photo attached at send time. The generator decides
    /// where it goes, or only borrows its colors; without a live generator
    /// it sits behind the sample (`featuringPhoto`). Retained across
    /// failure/retry; cleared when applied or on stop. Nil means text-only
    /// (unchanged behavior).
    @ObservationIgnored var featuredAssetID: String?
    /// The attached file was no picture Sill can open.
    @ObservationIgnored var attachedUnreadable = false
    /// Asset id of a picture the generator found on the web for this turn.
    @ObservationIgnored private var webPictureID: String?
    /// The same picture for the review renders. A photo the user attached never goes there.
    @MainActor private static var webPicture: UIImage?
    /// Small copy of the attached photo, for the sent message.
    @ObservationIgnored var attachedThumbnail: UIImage?
    /// What was attached to which message.
    private(set) var pictures: [UUID: UIImage] = [:]
    @ObservationIgnored private var liveBindings: Bindings?
    @ObservationIgnored private var liveTask: Task<Void, Never>?
    /// Live values the server sent along for the review pictures. The design's
    /// own link only answers once the build is done.
    @ObservationIgnored private var draftWeb: [String: JSONValue]?
    /// Set in first-run onboarding, where only a few changes are free. Called
    /// instead of starting another one; the sentence stays in `prompt`.
    @ObservationIgnored var onNeedsPlan: (() -> Void)?
    /// A Developer menu walkthrough keeps its own chat after a pretend purchase.
    @ObservationIgnored var isOnboardingSimulation = false
    private var state: WidgetChatState
    /// Real values for the design on screen. See `DraftLiveValues`.
    private(set) var live = DraftLiveValues()
    /// The values that belonged to the design before the running build.
    @ObservationIgnored private var settledLive = DraftLiveValues()
    private(set) var isLoadingLive = false
    private(set) var buildStarted: Date?
    private(set) var buildSeconds: Int?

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
    var design: WidgetDesign? { state.design }
    var isGenerating: Bool { state.isGenerating }
    var errorMessage: String? { state.errorMessage }

    var isEditing: Bool { widgetID != nil }
    var title: String { design?.name ?? "New widget" }
    var sizeLabel: String { sizes.count == WidgetSize.allCases.count ? "All three" : size.title }
    var hasChanges: Bool { state.hasChanges }
    var changes: Int { state.changes }
    var canSave: Bool { state.canSave }
    var completedTurns: [WidgetChatTurn] { state.completedTurns }
    /// Set once the design is in the library.
    @ObservationIgnored var isSaved = false
    /// True while leaving would lose work. The library then keeps this chat.
    var isUnfinished: Bool { !isSaved && state.isUnfinished }
    /// A finished new widget whose values are in. Once its chat is closed the
    /// library saves it without asking. Edits to a saved one still ask.
    var isReadyToKeep: Bool {
        !isSaved && !isEditing && canSave && state.question == nil && !isLoadingLive
    }
    /// Photos only this chat uses. The asset sweep must leave them alone.
    var assetIDs: Set<String> {
        (design?.referencedAssetIDs ?? []).union([featuredAssetID, webPictureID].compactMap { $0 })
    }
    var allowanceWarningText: String? {
        guard let status = allowanceStatus, status.shouldWarn, !status.isAtLimit else {
            return nil
        }
        return status.warningText
    }
    /// Observable signature so the chat screen refreshes its warning/limit
    /// message when RevenueCat's entitlement or trial/paid phase changes.
    var entitlementSignature: String {
        "\(billing?.isPremium ?? false)-\(billing?.premiumPhase.rawValue ?? PremiumPhase.none.rawValue)"
    }

    init(
        choice: WidgetSizeChoice, prompt: String?, testOptions: SillUITestOptions,
        generator: (any WidgetGenerating)? = nil,
        asyncGenerator: (any AsyncWidgetGenerating)? = nil,
        billing: BillingService? = nil,
        allowance: BuildAllowanceController? = nil
    ) {
        widgetID = nil
        size = choice.initialSize
        sizes = choice.sizes
        state = WidgetChatState()
        self.prompt = prompt ?? ""
        self.testOptions = testOptions
        shouldFailOnce = testOptions.failOnce
        self.generator = generator ?? Self.sampleGenerator()
        self.asyncGenerator = asyncGenerator ?? Self.bridgeGenerator(testOptions: testOptions)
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
        widgetID = widget.id
        state = WidgetChatState(original: design, turns: widget.chat ?? [])
        self.size = size
        sizes = WidgetSize.allCases.filter { design.layout(for: $0) != nil }
        prompt = ""
        self.testOptions = testOptions
        shouldFailOnce = testOptions.failOnce
        self.generator = generator ?? Self.sampleGenerator()
        self.asyncGenerator = asyncGenerator ?? Self.bridgeGenerator(testOptions: testOptions)
        self.billing = billing
        self.allowance = allowance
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
        guard canSave, let design else { return nil }
        return SillOnboardingDraft(design: design, size: size.rawValue, turns: completedTurns, changes: changes)
    }

    private static func sampleGenerator() -> SampleGenerationService {
        SampleGenerationService(sampleProvider: { kind in
            ExampleLibrary.design(kind: kind)
        })
    }

    /// The personal local bridge in DEBUG and TestFlight builds. UI tests
    /// always run the samples, and App Store builds never see the bridge
    /// URL, so a leftover value in Config.xcconfig cannot ship a personal
    /// endpoint to the public.
    private static func bridgeGenerator(testOptions: SillUITestOptions) -> (any AsyncWidgetGenerating)? {
        #if DEBUG || SILL_TESTFLIGHT
        guard !testOptions.enabled else { return nil }
        let configuredURL = (try? AppConfig.load())?.generationBaseURL
        guard let baseURL = BridgeSettings.effectiveURL(configured: configuredURL) else { return nil }
        let configuredToken = (try? AppConfig.load())?.generationBridgeToken ?? ""
        return LocalBridgeGenerationService(
            baseURL: baseURL,
            token: BridgeSettings.effectiveToken(configured: configuredToken),
            model: BridgeSettings.model
        ) { designData, renderSizes, web in
            await renderForReview(designData: designData, sizes: renderSizes, web: web)
        }
        #else
        return nil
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
        for widgetSize in sizes where design.layout(for: widgetSize) != nil {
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
                .frame(width: widgetSize.referenceWidth, height: widgetSize.referenceHeight)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 2
                guard let png = renderer.uiImage?.pngData() else { continue }
                images.append(RemoteRenderImage(size: widgetSize, dark: dark, data: png))
            }
        }
        return images
    }

    var canUndo: Bool { state.canUndo }

    func send() {
        if state.undo(prompt) {
            prompt = ""
            buildSeconds = nil
            restoreLive(DraftLiveValues())
            return
        }
        guard !state.isGenerating, pendingReservation == nil else { return }
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        // An answer to a question still belongs to a change that was allowed.
        if let onNeedsPlan, state.question == nil,
           FirstRunRules.changeNeedsPlan(changes: state.changes, isPremium: billing?.isPremium ?? false) {
            if billing != nil { Telemetry.capture(SillEvent.buildBlocked) }
            onNeedsPlan()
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
        guard let turn = state.send(prompt) else {
            refundOrphan(reservation)
            return
        }
        prompt = ""
        if let reservation {
            pendingReservation = PendingReservation(turnID: turn.id, reservation: reservation)
        }
        generate(turn)
    }

    func retry() {
        guard !state.isGenerating, pendingReservation == nil,
              state.errorMessage != nil, state.inFlightTurnID != nil else { return }
        let reservation: BuildAllowanceReservation?
        switch reserveAllowance(for: isEditing ? .change : .create) {
        case .blocked:
            if billing != nil { Telemetry.capture(SillEvent.buildBlocked) }
            return
        case .allowed(let value):
            reservation = value
        }
        guard let turn = state.retry() else {
            refundOrphan(reservation)
            return
        }
        if let reservation {
            pendingReservation = PendingReservation(turnID: turn.id, reservation: reservation)
        }
        if billing != nil { Telemetry.capture(SillEvent.buildRetried) }
        generate(turn)
    }

    func editFailedPrompt() {
        // Edit-and-resend is text-only unless the photo is re-attached, so
        // the retained photo id does not carry into the resent prompt.
        featuredAssetID = nil
        attachedUnreadable = false
        if let sentence = state.editFailedPrompt() { prompt = sentence }
    }

    func stop() {
        featuredAssetID = nil
        attachedUnreadable = false
        guard state.isGenerating else { return }
        if billing != nil { Telemetry.capture(SillEvent.buildStopped) }
        generation?.cancel()
        generation = nil
        settleAnyRefund()
        turnBaseline = nil
        if let sentence = state.stop() { prompt = sentence }
        restoreLive(settledLive)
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
        live = values
        isLoadingLive = false
        reloadLive()
    }

    // MARK: Builds and changes allowance

    private struct PendingReservation {
        let turnID: UUID
        let reservation: BuildAllowanceReservation
    }

    private struct TurnBaseline {
        let turnID: UUID
        let design: WidgetDesign?
    }

    private enum AllowanceStart {
        case allowed(BuildAllowanceReservation?)
        case blocked
    }

    /// Refresh the quiet usage/warning state shown in the composer. Free
    /// accounts are reported as not enforced, so their flow is unchanged.
    func refreshAllowance() {
        guard let allowance, let billing else { return }
        allowance.refresh(billing: billing)
        adoptAllowanceStatus()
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
        guard let decision = allowance.reserve(action: action, billing: billing) else {
            adoptAllowanceStatus()
            if allowanceBlockMessage == nil {
                allowanceBlockMessage = allowance.errorMessage
                    ?? "Couldn't check your builds and changes right now. Try again."
            }
            return .blocked
        }
        switch decision {
        case .allowed(let reservation):
            adoptAllowanceStatus()
            return .allowed(reservation)
        case .denied, .throttled:
            adoptAllowanceStatus()
            if allowanceBlockMessage == nil, let status = allowance.status {
                allowanceBlockMessage = status.limitMessage
            }
            return .blocked
        }
    }

    private func adoptAllowanceStatus() {
        guard let allowance else {
            allowanceStatus = nil
            allowanceBlockMessage = nil
            return
        }
        allowanceStatus = allowance.status
        if let error = allowance.errorMessage {
            allowanceBlockMessage = error
        } else if let status = allowance.status, status.isAtLimit {
            allowanceBlockMessage = status.limitMessage
        } else {
            allowanceBlockMessage = nil
        }
    }

    private func refundOrphan(_ reservation: BuildAllowanceReservation?) {
        guard let reservation, let allowance, let billing else { return }
        allowance.refund(reservation, billing: billing)
        adoptAllowanceStatus()
    }

    private func settleCommit(for turnID: UUID) {
        if billing != nil {
            Telemetry.capture(SillEvent.buildApplied)
            if let buildStarted {
                Telemetry.capture(SillMetric.applied(seconds: Int(Date.now.timeIntervalSince(buildStarted))))
            }
        }
        guard let pending = pendingReservation, pending.turnID == turnID else { return }
        pendingReservation = nil
        guard let allowance, let billing else { return }
        allowance.commit(pending.reservation, billing: billing)
        adoptAllowanceStatus()
    }

    private func settleRefund(for turnID: UUID) {
        guard let pending = pendingReservation, pending.turnID == turnID else { return }
        pendingReservation = nil
        guard let allowance, let billing else { return }
        allowance.refund(pending.reservation, billing: billing)
        adoptAllowanceStatus()
    }

    private func settleAnyRefund() {
        guard let pending = pendingReservation else { return }
        pendingReservation = nil
        guard let allowance, let billing else { return }
        allowance.refund(pending.reservation, billing: billing)
        adoptAllowanceStatus()
    }

    private func appliedChange(for turnID: UUID, result: WidgetDesign) -> Bool {
        guard let baseline = turnBaseline, baseline.turnID == turnID else { return true }
        return baseline.design != result
    }

    private func generate(_ turn: WidgetChatTurn) {
        settledLive = live
        if let attachedThumbnail { pictures[turn.id] = attachedThumbnail }
        attachedThumbnail = nil
        if turnBaseline?.turnID != turn.id {
            turnBaseline = TurnBaseline(turnID: turn.id, design: state.design)
        }
        if billing != nil {
            Telemetry.capture(SillEvent.buildStarted)
            let choice: SillMetric.Size = sizes.count == WidgetSize.allCases.count ? .all : SillMetric.Size(rawValue: size.rawValue) ?? .medium
            Telemetry.capture(SillMetric.build(size: choice, editing: isEditing))
        }
        state.begin(turn)
        buildStarted = .now
        buildSeconds = nil
        draftWeb = nil
        // UI test snapshots and taps can take seconds; keep the test build
        // open long enough that 'close chat mid-build' does not race it.
        let delay: Duration = testOptions.slowGeneration ? .seconds(20) : .milliseconds(700)
        generation = Task { [weak self] in
            let awake = BuildStayAwake()
            defer { awake.end() }
            guard let self else { return }
            do {
                try await Task.sleep(for: delay)
                try Task.checkCancellation()
                if !canGenerate {
                    stop()
                    return
                }
                if let asyncGenerator {
                    await deliverRemote(turn, using: asyncGenerator)
                } else {
                    await deliver(turn)
                }
            } catch {
                settleRefund(for: turn.id)
            }
        }
    }

    /// Live bridge path: stream the reply, show checker-passing partials,
    /// and land the design when `done` arrives. The failure switches from
    /// UI tests apply here too so retry and stop stay exercised.
    private func deliverRemote(_ turn: WidgetChatTurn, using service: any AsyncWidgetGenerating) async {
        guard state.inFlightTurnID == turn.id else { return }
        if shouldFailOnce {
            shouldFailOnce = false
            fail(ChatCompletion.interruptedMessage)
            settleRefund(for: turn.id)
            generation = nil
            return
        }

        guard var request = state.lastRequest else { return }
        webPictureID = nil
        Self.webPicture = nil
        request.picture = attachedPicture()
        let existing = state.design
        let requestedSizes = sizes
        do {
            let result = try await service.generate(
                request: request, sizes: requestedSizes, existing: existing
            ) { [weak self] event in
                if case .picture(let url, _) = event {
                    await self?.keepWebPicture(url, for: turn.id)
                    return
                }
                // The bridge calls this from its URLSession task; state is
                // main-actor isolated, so hop before touching it.
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    guard self.state.inFlightTurnID == turn.id else { return }
                    self.state.note(event)
                    switch event {
                    case .partial(let data):
                        if var design = try? JSONDecoder().decode(WidgetDesign.self, from: data) {
                            if let id = self.pictureID { design = design.placingAttachment(assetID: id) }
                            self.state.setPartialDesign(design)
                            self.refreshLive(for: design)
                        }
                    case .renderRequest(_, _, _, let web?), .values(let web):
                        self.draftWeb = web
                        self.live.web = web
                    // The bridge also throws its terminal error after streaming it.
                    // Let the catch block settle the attempt before offering Retry.
                    default:
                        break
                    }
                }
            }
            guard state.inFlightTurnID == turn.id else {
                settleRefund(for: turn.id)
                turnBaseline = nil
                return
            }
            var design = result.design
            if let id = pictureID { design = design.placingAttachment(assetID: id) }
            featuredAssetID = nil
            attachedUnreadable = false
            buildSeconds = buildStarted.map { max(1, Int(Date.now.timeIntervalSince($0))) }
            let applied = appliedChange(for: turn.id, result: design)
            state.complete(turn.id, result: .init(design: design, reply: result.reply))
            webPictureID = nil
            refreshLive(for: design, force: true)
            if applied {
                settleCommit(for: turn.id)
            } else {
                if billing != nil { Telemetry.capture(SillEvent.buildUnchanged) }
                settleRefund(for: turn.id)
            }
            turnBaseline = nil
            generation = nil
        } catch let question as ChatQuestion {
            settleRefund(for: turn.id)
            turnBaseline = nil
            state.ask(turn.id, question)
            if billing != nil { Telemetry.capture(SillEvent.buildQuestion) }
            restoreLive(settledLive)
            generation = nil
        } catch is CancellationError {
            settleRefund(for: turn.id)
            return
        } catch {
            settleRefund(for: turn.id)
            guard state.inFlightTurnID == turn.id else { return }
            fail(error.localizedDescription)
            generation = nil
        }
    }

    /// What goes where the design says "attached".
    private var pictureID: String? { webPictureID ?? featuredAssetID }

    /// Downloads a picture once and keeps it like an attached photo, so the
    /// widget never needs the network to show it.
    private func keepWebPicture(_ url: URL, for turnID: UUID) async {
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("Mozilla/5.0 (compatible; widget-client/1.0)", forHTTPHeaderField: "User-Agent")
        guard let (file, response) = try? await URLSession.shared.download(for: request) else { return }
        defer { try? FileManager.default.removeItem(at: file) }
        let bytes = (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? .max
        guard (response as? HTTPURLResponse)?.statusCode == 200, bytes <= 12_000_000,
              let jpeg = await Task.detached(operation: { PhotoEncoding.downsampledJPEG(fromURL: file, maxSide: 1200) }).value,
              state.inFlightTurnID == turnID
        else { return }
        let id = UUID().uuidString.lowercased()
        guard (try? AssetStore(appGroup: Bundle.main.appGroupID)?.writeAsset(id: id, jpeg: jpeg)) != nil else { return }
        webPictureID = id
        Self.webPicture = UIImage(data: jpeg)
    }

    /// Colors and shape only: the photo stays on the phone.
    private func attachedPicture() -> ChatPicture? {
        if let featuredAssetID,
           let jpeg = AssetStore(appGroup: Bundle.main.appGroupID)?.readAsset(id: featuredAssetID),
           let found = PhotoColors.main(of: jpeg) {
            return ChatPicture(colors: found.colors, shape: found.shape)
        }
        return attachedUnreadable ? ChatPicture(colors: [], shape: "") : nil
    }

    /// What the phone knows for this design: read just now, or last saved.
    var phoneValues: PhoneValues {
        live.phone ?? widgetID.map { PhoneValues.saved(id: $0) } ?? PhoneValues()
    }

    /// Live values, or what the widget being edited last stored.
    var shownWeather: WeatherData? {
        live.weather ?? widgetID.flatMap {
            WeatherSnapshotStore(appGroup: Bundle.main.appGroupID)?.read(id: $0)?.values?.weatherData
        }
    }
    var shownHealth: HealthData? {
        live.health ?? widgetID.flatMap {
            HealthSnapshotStore(appGroup: Bundle.main.appGroupID)?.read(id: $0)?.healthData(at: .now, calendar: .current)
        }
    }
    var shownWeb: [String: JSONValue]? {
        live.web ?? widgetID.flatMap {
            WebSnapshotStore(appGroup: Bundle.main.appGroupID)?.read(id: $0)?.values?.widgetCoreFields
        }
    }
    var shownState: WidgetInteractionState? {
        widgetID.flatMap { WidgetStateStore(appGroup: Bundle.main.appGroupID)?.read(id: $0) }
    }

    /// Reads the sources again, for example after access was allowed.
    func reloadLive() {
        guard let design else { return }
        refreshLive(for: design, force: true)
    }

    /// Loads real values when the design's sources change. `force` also
    /// retries a source that was not ready while the design was streaming.
    private func refreshLive(for design: WidgetDesign, force: Bool = false) {
        guard force || design.bindings != liveBindings else { return }
        let sameSource = design.bindings == liveBindings
        liveBindings = design.bindings
        liveTask?.cancel()
        if !sameSource { live = DraftLiveValues(web: draftWeb) }
        guard design.bindings != nil else {
            isLoadingLive = false
            return
        }
        isLoadingLive = true
        liveTask = Task { [weak self] in
            let loaded = await DraftLiveValues.load(design.bindings)
            guard let self, !Task.isCancelled else { return }
            live = DraftLiveValues(
                weather: loaded.weather ?? live.weather, web: loaded.web ?? live.web,
                health: loaded.health ?? live.health, phone: loaded.phone
            )
            isLoadingLive = false
        }
    }

    /// Streams the reply word by word, then lands the design. Until the
    /// design lands the previous design stays on screen, and saving stays
    /// off because `isGenerating` is still true.
    private func deliver(_ turn: WidgetChatTurn) async {
        guard state.inFlightTurnID == turn.id else { return }
        if shouldFailOnce {
            shouldFailOnce = false
            fail(ChatCompletion.interruptedMessage)
            settleRefund(for: turn.id)
            generation = nil
            return
        }

        guard var result = generator.generate(
            prompt: turn.prompt, sizes: sizes, existing: state.design,
            now: .now, calendar: .current
        ) else {
            fail(ChatCompletion.missingSampleMessage)
            settleRefund(for: turn.id)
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
            guard state.inFlightTurnID == turn.id else {
                settleRefund(for: turn.id)
                return
            }
            state.setStreamingReply(streamed, to: turn.id)
            do {
                try await Task.sleep(for: .milliseconds(35))
                try Task.checkCancellation()
            } catch {
                settleRefund(for: turn.id)
                return
            }
        }

        guard state.inFlightTurnID == turn.id else {
            settleRefund(for: turn.id)
            return
        }
        let applied = appliedChange(for: turn.id, result: result.design)
        state.complete(turn.id, result: result)
        if applied {
            settleCommit(for: turn.id)
        } else {
            if billing != nil { Telemetry.capture(SillEvent.buildUnchanged) }
            settleRefund(for: turn.id)
        }
        turnBaseline = nil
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

/// A locked phone suspends Sill, which drops the reply and loses the build.
/// The screen stays on while one runs, and leaving Sill gets the extra time
/// iOS allows.
// ponytail: about 30 seconds in the background. Fetch the finished design
// from the server afterwards when longer absences have to survive.
@MainActor
private final class BuildStayAwake {
    private static var running = 0
    private var background = UIBackgroundTaskIdentifier.invalid

    init() {
        Self.running += 1
        UIApplication.shared.isIdleTimerDisabled = true
        background = UIApplication.shared.beginBackgroundTask(withName: "Widget build") { [weak self] in
            self?.endBackground()
        }
    }

    func end() {
        Self.running -= 1
        if Self.running == 0 { UIApplication.shared.isIdleTimerDisabled = false }
        endBackground()
    }

    private func endBackground() {
        guard background != .invalid else { return }
        UIApplication.shared.endBackgroundTask(background)
        background = .invalid
    }
}
