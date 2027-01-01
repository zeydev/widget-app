import Foundation

// MARK: - Size choice

/// What the size picker hands to a new chat. `.all` builds one design with
/// the three standard layouts so the preview can switch between them.
public enum WidgetSizeChoice: String, CaseIterable, Identifiable, Sendable {
    case small, medium, large, extraLarge, all

    /// The choices this iPhone can place.
    public static var available: [WidgetSizeChoice] {
        allCases.filter { $0.initialSize.isAvailable }
    }

    public var id: Self { self }

    public var title: String {
        self == .all ? "All three" : initialSize.title
    }

    public var sizes: [WidgetSize] {
        self == .all ? WidgetSize.standard : [initialSize]
    }

    public var initialSize: WidgetSize {
        switch self {
        case .small: .small
        case .large: .large
        case .extraLarge: .extraLarge
        case .medium, .all: .medium
        }
    }
}

/// A new chat starts with one size. Mixing is opt-in and never adds
/// layouts on its own. Keep the first choice as the preview when possible.
public struct WidgetSizeSelection: Equatable, Sendable {
    public private(set) var primary: WidgetSizeChoice = .medium
    public private(set) var sizes: [WidgetSize] = [.medium]
    public private(set) var isMixing = false

    public init() {}

    public mutating func toggleMixing() {
        isMixing.toggle()
        if !isMixing { sizes = [primary.initialSize] }
    }

    public mutating func pick(_ choice: WidgetSizeChoice) {
        guard choice != .all else { return }
        let size = choice.initialSize
        guard isMixing else {
            primary = choice
            sizes = [size]
            return
        }
        if sizes.contains(size) {
            guard sizes.count > 1 else { return }
            sizes.removeAll { $0 == size }
            if primary.initialSize == size, let first = sizes.first {
                primary = WidgetSizeChoice(rawValue: first.rawValue) ?? .medium
            }
        } else {
            sizes = WidgetSize.allCases.filter { $0 == size || sizes.contains($0) }
        }
    }
}

// MARK: - Chat turns and state

public struct WidgetChatTurn: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let prompt: String
    public var reply: String?
    public internal(set) var isConnectionConfirmation: Bool?
    var sampleConnectorID: String?
    /// The address the finished widget reads, so "the first source" can be found again.
    public var source: String?
    /// Local focus edits stay in the transcript but never steer later generation.
    var isLockScreenEdit: Bool?

    public init(prompt: String) {
        id = UUID()
        self.prompt = prompt
    }

    public init(id: UUID, prompt: String, reply: String? = nil) {
        self.id = id
        self.prompt = prompt
        self.reply = reply
    }
}

/// The first chat claims its starters when presented, before any autosave.
/// Returning from the size picker or preview keeps the same ID. A previous
/// widget or draft is evidence of an earlier chat on upgrade.
@MainActor
public enum CreationChatHistory {
    public static let testKey = "sill.uiTest.firstCreationChat"

    @discardableResult
    public static func open(
        _ id: String, testing: Bool, existing: Bool = false, defaults: UserDefaults = .standard
    ) -> Bool {
        let key = testing ? testKey : "sill.firstCreationChat"
        if defaults.string(forKey: key) == nil {
            let hasHistory = existing || (!testing && defaults.bool(forKey: "sill.hasEverHadWidget"))
            defaults.set(hasHistory ? "previous" : id, forKey: key)
        }
        return defaults.string(forKey: key) == id
    }
}

/// What the user said to a question from Sill.
public struct ChatAnswer: Codable, Equatable, Sendable {
    public let question: String
    public let answer: String

    public let sampleConnectorID: String?

    public init(question: String, answer: String, sampleConnectorID: String? = nil) {
        self.sampleConnectorID = sampleConnectorID
        self.question = question
        self.answer = answer
    }
}

/// A question Sill asks when it is not sure what the user means. The service
/// throws it, because the build ends without a design.
public struct ChatQuestion: Error, Codable, Equatable, Sendable {
    public let text: String
    /// Likely answers to tap. Empty when only the user can know.
    public let options: [String]

    /// A catalog ID, never a sign-in URL. Absent in older saved chats.
    public let connectorID: String?

    public init(text: String, options: [String], connectorID: String? = nil) {
        self.connectorID = connectorID
        self.text = text
        self.options = options
    }
}

/// An attached picture as the generator learns about it: its main colors
/// and its shape. The picture itself stays on the phone. No colors means a
/// file Sill could not open.
public struct ChatPicture: Codable, Equatable, Sendable {
    public let colors: [String]
    public let shape: String

    public init(colors: [String], shape: String) {
        self.colors = colors
        self.shape = shape
    }
}

/// One request to the generator: the sentence and what was answered since.
public struct ChatRequest: Codable, Equatable, Sendable {
    public let prompt: String
    public let answers: [ChatAnswer]
    /// What was asked before in this chat, oldest first, so an edit
    /// understands "both" or "like before".
    public let earlier: [String]
    /// What the phone tells about an attached picture.
    public var picture: ChatPicture?
    /// Requests the server's limited first-widget allowance. Never authorizes access.
    public var onboardingPreview: Bool?
    /// Also set during paid onboarding and replay, independent of billing.
    public var isOnboarding: Bool?
    /// Names this try, so its result can be fetched after the phone was away.
    public var buildID: UUID?

    public init(prompt: String, answers: [ChatAnswer], earlier: [String] = []) {
        self.prompt = prompt
        self.answers = answers
        self.earlier = earlier
    }

    /// The whole request as one sentence, to send it again later.
    public var sentence: String {
        ([prompt] + answers.map(\.answer)).joined(separator: ", ")
    }
}

public enum ChatCompletion {
    public static let interruptedMessage =
        "The sample build was interrupted. Your sentence is kept, so you can try again."
    /// Shown for a build that was running when Sill was closed.
    public static let closedMessage =
        "Sill was closed before this was finished. Your sentence is kept, so you can try again."
    /// Shown when the person stopped a build while another message was waiting.
    public static let stoppedMessage =
        "You stopped this one. Your sentence is kept, so you can try again."
    public static let missingSampleMessage =
        "Sill couldn't load this sample. Your sentence is kept."
}

/// Pure chat state for the create and edit flow. The App session owns the
/// observable wrapper, the generation task, and timing. Every transition
/// that decides what the transcript shows lives here so it can be unit
/// tested without a simulator.
public struct WidgetChatState {
    public private(set) var turns: [WidgetChatTurn] = []
    public private(set) var design: WidgetDesign?
    public private(set) var isGenerating = false
    public private(set) var errorMessage: String?
    public private(set) var inFlightTurnID: UUID?
    /// The try at the unfinished turn that may still answer. Try again keeps
    /// the turn and gets a new one; Stop leaves none.
    private var attempt: UUID?
    /// The open question. It stays while its answer is being worked on, so
    /// a retry sends the same thing, and goes away once a design lands.
    public private(set) var question: ChatQuestion?
    /// Kept separately because an answer can bring a different photo.
    public private(set) var questionPhoto: ChatDraft.Attachment?
    /// The request that led to the question, with earlier answers.
    private var asked: ChatRequest?
    /// The request behind the newest turn.
    public private(set) var lastRequest: ChatRequest?
    /// Steps of the newest build. They stay after it ends.
    public private(set) var progress = BuildProgress()
    /// The last finished design. Partials are drawn over it, and a failed or
    /// stopped build goes back to it, so a half-built one is never kept.
    private var settledDesign: WidgetDesign?
    /// Finished designs before the current one, newest last.
    private var earlier: [(design: WidgetDesign, selection: WidgetSize?)] = []
    private var selection: WidgetSize?
    public let original: WidgetDesign?
    /// Finished changes to a design that was already there. An undo does not
    /// give one back, and a build that failed or was stopped does not count.
    public private(set) var changes: Int

    public init(
        original: WidgetDesign? = nil, design: WidgetDesign? = nil,
        turns: [WidgetChatTurn] = [], changes: Int = 0
    ) {
        self.changes = changes
        self.original = original
        self.design = design ?? original
        settledDesign = design ?? original
        self.turns = turns
    }

    /// Longer messages are cut when they are sent.
    static let promptLimit = 500

    public var hasChanges: Bool { design != nil && design != original }
    /// A partial must never change the next request or the selected canvas.
    public var settledSizes: [WidgetSize] {
        WidgetSize.allCases.filter { settledDesign?.layout(for: $0) != nil }
    }

    public func previewSize(initial: WidgetSize) -> WidgetSize {
        let sizes = settledSizes
        guard !sizes.isEmpty else { return initial }
        if let selection, sizes.contains(selection) { return selection }
        return sizes.contains(initial) ? initial : sizes[0]
    }

    public mutating func selectPreviewSize(_ size: WidgetSize) {
        if settledSizes.contains(size) { selection = size }
    }

    /// An answer may be stopped or reworded without ending the question.
    public var keepsTurnPhoto: Bool { inFlightTurnID != nil || question != nil }

    /// A fresh text reply drops the failed turn's attachment. If there is no
    /// open question, restoring its photo simply clears the failed photo.
    public func shouldRestoreQuestionPhoto(hasNewAttachment: Bool) -> Bool {
        errorMessage != nil && !hasNewAttachment
    }


    public var canSave: Bool { hasChanges && !isGenerating && errorMessage == nil }
    /// Leaving the chat now would lose something, so it has to stay reachable.
    public var isUnfinished: Bool {
        isGenerating || hasChanges || errorMessage != nil || question != nil
    }
    public var completedTurns: [WidgetChatTurn] {
        turns.filter { $0.reply != nil && $0.id != inFlightTurnID }
    }

    @discardableResult
    public mutating func send(
        _ prompt: String, connectionConfirmed: Bool = false, sampleConnectorID: String? = nil
    ) -> WidgetChatTurn? {
        let sentence = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isGenerating, !sentence.isEmpty else { return nil }
        if errorMessage != nil { _ = removeUnfinishedTurn() }
        var turn = WidgetChatTurn(prompt: String(sentence.prefix(Self.promptLimit)))
        if connectionConfirmed, question?.connectorID != nil {
            turn.isConnectionConfirmation = true
        } else if let sampleConnectorID, question?.connectorID == sampleConnectorID {
            turn.sampleConnectorID = sampleConnectorID
        }
        turns.append(turn)
        return turn
    }

    /// Retained for legacy transcript tests. The v1 app cannot apply accessory edits.
    @discardableResult
    mutating func applyLockScreenEdit(_ prompt: String) -> Bool {
        guard !isGenerating, let result = design?.lockScreenEdit(prompt),
              let turn = send(prompt) else { return false }
        turns[turns.count - 1].isLockScreenEdit = true
        begin(turn)
        complete(turn.id, result: result)
        return true
    }

    public var canUndo: Bool { !earlier.isEmpty && !isGenerating }

    /// Whether a message only asks to go back. "Undo the green" is an edit.
    public static func isUndo(_ prompt: String) -> Bool {
        let words = prompt.lowercased()
            .components(separatedBy: CharacterSet.letters.inverted)
            .filter { !$0.isEmpty && $0 != "please" }
            .joined(separator: " ")
        return [
            "undo", "undo that", "undo it", "undo this", "undo last change", "undo the last change",
            "go back", "revert", "revert that", "revert it", "change it back", "put it back",
        ].contains(words)
    }

    /// Puts the previous design back at once, with no generation. Returns
    /// false when the message is not an undo or there is nothing to undo.
    public mutating func undo(_ prompt: String) -> Bool {
        guard canUndo, Self.isUndo(prompt), var turn = send(prompt) else { return false }
        turn.reply = "Done. This is the version before your last change."
        turns[turns.count - 1] = turn
        let previous = earlier.removeLast()
        design = previous.design
        selection = previous.selection
        settledDesign = design
        errorMessage = nil
        question = nil
        questionPhoto = nil
        asked = nil
        progress = BuildProgress()
        return true
    }

    /// Starts a new attempt at the turn. Whatever arrives for it has to pass
    /// `isCurrent` first. Nil when the turn is not the newest one.
    @discardableResult
    public mutating func begin(_ turn: WidgetChatTurn) -> UUID? {
        guard turns.last?.id == turn.id else { return nil }
        let attempt = UUID()
        self.attempt = attempt
        inFlightTurnID = turn.id
        lastRequest = request(for: turn)
        isGenerating = true
        errorMessage = nil
        progress = BuildProgress()
        return attempt
    }

    /// Waits again for a build that was running when Sill was closed. It went
    /// on without the phone, so this is the same attempt and not a new one.
    public mutating func rejoin(_ buildID: UUID) -> WidgetChatTurn? {
        guard !isGenerating, lastRequest != nil,
              let turn = turns.last, turn.id == inFlightTurnID else { return nil }
        attempt = buildID
        isGenerating = true
        errorMessage = nil
        progress = BuildProgress()
        return turn
    }

    /// False once the attempt was stopped, finished or replaced.
    public func isCurrent(_ attempt: UUID) -> Bool {
        self.attempt == attempt && inFlightTurnID != nil
    }

    public mutating func note(_ event: RemoteGenerationEvent) {
        guard isGenerating else { return }
        progress.apply(event)
    }

    /// What to send for a turn. An answer goes along with the first sentence.
    private func request(for turn: WidgetChatTurn) -> ChatRequest {
        guard let question, let asked else {
            return ChatRequest(
                prompt: turn.prompt, answers: [],
                earlier: turns.filter {
                    $0.id != turn.id && $0.reply != nil && $0.isLockScreenEdit != true
                }.suffix(10).map { turn in
                    turn.source.map { "\(turn.prompt) (this read \($0))" } ?? turn.prompt
                }
            )
        }
        return ChatRequest(
            prompt: asked.prompt,
            answers: asked.answers + [ChatAnswer(question: question.text, answer: turn.prompt, sampleConnectorID: turn.sampleConnectorID)],
            earlier: asked.earlier
        )
    }

    /// Ends a build with a question instead of a design.
    public mutating func ask(_ turnID: UUID, _ question: ChatQuestion, photo: ChatDraft.Attachment? = nil) {
        guard turns.last?.id == turnID, inFlightTurnID == turnID else { return }
        asked = lastRequest
        questionPhoto = photo
        self.question = question
        turns[turns.count - 1].reply = question.text
        design = settledDesign
        isGenerating = false
        inFlightTurnID = nil
        attempt = nil
        errorMessage = nil
        progress = BuildProgress()
    }

    @discardableResult
    public mutating func retry() -> WidgetChatTurn? {
        guard errorMessage != nil,
              let turn = turns.last, turn.id == inFlightTurnID else { return nil }
        errorMessage = nil
        isGenerating = true
        return turn
    }

    @discardableResult
    public mutating func editFailedPrompt() -> String? {
        guard errorMessage != nil else { return nil }
        let prompt = removeUnfinishedTurn()
        errorMessage = nil
        return prompt
    }

    @discardableResult
    public mutating func stop() -> String? {
        guard isGenerating else { return nil }
        isGenerating = false
        design = settledDesign
        return removeUnfinishedTurn()
    }

    /// Stops the build but keeps its sentence in the chat, with Try again.
    public mutating func stopKeepingTurn() {
        guard isGenerating else { return }
        attempt = nil
        fail(ChatCompletion.stoppedMessage)
    }

    public mutating func setStreamingReply(_ reply: String, to turnID: UUID) {
        guard let index = turns.firstIndex(where: { $0.id == turnID }) else { return }
        turns[index].reply = reply
    }

    /// Shows a checker-passing partial design while generation continues.
    /// `complete` still owns the final design; this only previews progress.
    public mutating func setPartialDesign(_ design: WidgetDesign) {
        guard isGenerating else { return }
        self.design = design
        self.design?.lockScreen = settledDesign?.lockScreen
    }

    /// Charge only for changes that actually landed, after restoring local focus
    /// choices and comparing with the last settled design (never a partial).
    @discardableResult
    public mutating func complete(_ turnID: UUID, result: SampleWidgetGeneration.Result) -> Bool {
        // `inFlightTurnID` must still name this turn: `fail` leaves it set,
        // so a success landing after a failure still completes the turn,
        // but once a completion (or stop/removal) has cleared it, a
        // duplicate or late callback is a no-op and cannot overwrite the
        // reply and design or clear a later error.
        guard let turn = turns.last, turn.id == turnID, inFlightTurnID == turnID else { return false }
        var finished = result.design
        if turn.isLockScreenEdit != true {
            finished.lockScreen = settledDesign?.lockScreen
        }
        let changed = settledDesign != finished
        if changed, let settledDesign {
            earlier.append((settledDesign, selection))
            let added = WidgetSize.allCases.filter { settledDesign.layouts[$0] == nil && finished.layouts[$0] != nil }
            if let first = added.first { selection = added.contains(.medium) ? .medium : first }
            changes += 1
        }
        design = finished
        settledDesign = finished
        question = nil
        questionPhoto = nil
        asked = nil
        turns[turns.count - 1].reply = result.reply
        turns[turns.count - 1].source = result.design.bindings?.web?.url
        isGenerating = false
        inFlightTurnID = nil
        attempt = nil
        errorMessage = nil
        return changed
    }

    /// A stream error and a thrown error can describe the same attempt.
    /// Only the first transition out of generation counts as a failure.
    public mutating func failActiveBuild(_ message: String) -> Bool {
        guard isGenerating else { return false }
        fail(message)
        return true
    }

    public mutating func fail(_ message: String) {
        // `inFlightTurnID` stays set so retry and edit can find the
        // unfinished turn. `complete` and `removeUnfinishedTurn` clear it.
        errorMessage = message
        isGenerating = false
        design = settledDesign
        progress.apply(.error(message))
    }

    @discardableResult
    private mutating func removeUnfinishedTurn() -> String? {
        attempt = nil
        guard let last = turns.last, last.id == inFlightTurnID else { return nil }
        inFlightTurnID = nil
        let removed = turns.removeLast()
        // A card action is not user-authored text. Stop or edit restores
        // the open card without putting its internal answer in the composer.
        if removed.isConnectionConfirmation == true || removed.sampleConnectorID != nil { return "" }
        return removed.prompt
    }
}

// MARK: - Keeping a chat for later

extension WidgetChatState {
    /// Everything needed to continue this chat after Sill was closed. A build
    /// that is running is kept as its sentence only: neither the half-built
    /// design nor the half-written reply is part of it.
    public struct Snapshot: Codable, Equatable, Sendable {
        /// A finished design an undo can go back to.
        public struct Earlier: Codable, Equatable, Sendable {
            public var design: WidgetDesign
            public var selection: WidgetSize?
        }

        public var turns: [WidgetChatTurn]
        /// The last finished design.
        public var design: WidgetDesign?
        /// The saved widget's design when an edit began. Nil for a new widget.
        public var original: WidgetDesign?
        public var changes: Int
        public var selection: WidgetSize?
        public var question: ChatQuestion?
        public var questionPhoto: ChatDraft.Attachment?
        var asked: ChatRequest?
        var lastRequest: ChatRequest?
        var earlier: [Earlier]
        /// The newest turn when it has no result: still building, or failed.
        public var unfinishedTurnID: UUID?
        /// Nil while the build was still running.
        public var errorMessage: String?
        /// The running build's name on the server, to fetch what it made.
        public var buildID: UUID?
    }

    /// Undo steps worth keeping on disk.
    private static let keptEarlier = 10

    public var snapshot: Snapshot {
        var turns = turns
        if let last = turns.last, last.id == inFlightTurnID { turns[turns.count - 1].reply = nil }
        return Snapshot(
            turns: turns, design: settledDesign, original: original, changes: changes,
            selection: selection, question: question, questionPhoto: questionPhoto, asked: asked, lastRequest: lastRequest,
            earlier: earlier.suffix(Self.keptEarlier).map { .init(design: $0.design, selection: $0.selection) },
            unfinishedTurnID: inFlightTurnID, errorMessage: errorMessage,
            buildID: isGenerating ? attempt : nil
        )
    }

    /// Continues a kept chat. Nothing is sent: a build that was running comes
    /// back as one that failed. `rejoin` can still wait for what it made.
    public init(restoring snapshot: Snapshot) {
        self.init(
            original: snapshot.original, design: snapshot.design,
            turns: snapshot.turns, changes: snapshot.changes
        )
        selection = snapshot.selection
        question = snapshot.question
        questionPhoto = snapshot.questionPhoto
        asked = snapshot.asked
        lastRequest = snapshot.lastRequest
        earlier = snapshot.earlier.map { ($0.design, $0.selection) }
        if let unfinished = snapshot.unfinishedTurnID, unfinished == turns.last?.id {
            inFlightTurnID = unfinished
            errorMessage = snapshot.errorMessage ?? ChatCompletion.closedMessage
        }
    }
}

// MARK: - Generation service seam

/// The seam between the chat UI and a design generator. The production
/// service replaces `SampleGenerationService` when it lands. The App
/// injects the sample lookup because the bundled designs live in the
/// app bundle, not in this package.
public protocol WidgetGenerating: Sendable {
    func generate(
        prompt: String, sizes: [WidgetSize], existing: WidgetDesign?,
        now: Date, calendar: Calendar
    ) -> SampleWidgetGeneration.Result?
}

/// Async generation for live services. The chat session drives it so it can
/// stream replies and answer vision render requests while the model works.
public protocol AsyncWidgetGenerating: Sendable {
    /// Throws `ChatQuestion` when the request is not clear enough to build.
    func generate(
        request: ChatRequest, sizes: [WidgetSize], existing: WidgetDesign?,
        onEvent: @escaping @Sendable (RemoteGenerationEvent) async -> Void
    ) async throws -> SampleWidgetGeneration.Result

    /// Waits for `request.buildID`, which was sent before Sill was closed.
    /// Sends nothing new. Throws when that build is gone.
    func resume(
        request: ChatRequest, existing: WidgetDesign?,
        onEvent: @escaping @Sendable (RemoteGenerationEvent) async -> Void
    ) async throws -> SampleWidgetGeneration.Result
}

extension AsyncWidgetGenerating {
    public func resume(
        request: ChatRequest, existing: WidgetDesign?,
        onEvent: @escaping @Sendable (RemoteGenerationEvent) async -> Void
    ) async throws -> SampleWidgetGeneration.Result {
        throw KeptBuildError.gone
    }
}

public enum KeptBuildError: Error, LocalizedError, Equatable, Sendable {
    case gone
    public var errorDescription: String? { ChatCompletion.closedMessage }
}

/// What the server answers about a build the phone left.
struct KeptBuild: Equatable, Sendable {
    let isWaiting: Bool
    /// One JSON object per event, as the stream would have sent them.
    let events: [String]

    /// Nil when the server does not know the build, or the answer is not one.
    init?(_ data: Data) {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let isWaiting = object["waiting"] as? Bool else { return nil }
        self.isWaiting = isWaiting
        events = (object["events"] as? [[String: Any]] ?? []).compactMap {
            (try? JSONSerialization.data(withJSONObject: $0)).flatMap { String(data: $0, encoding: .utf8) }
        }
    }
}

/// The live generator's client. It streams the pipeline's events, renders each
/// design the server asks about with the injected renderer, and posts the PNGs
/// back. The server is the personal PC bridge in test builds (the app target
/// gates that) or Sill's hosted functions, which speak the same events.
public struct LocalBridgeGenerationService: AsyncWidgetGenerating {
    public typealias RenderHandler = @Sendable (
        _ design: Data, _ sizes: [WidgetSize], _ web: [String: JSONValue]?
    ) async -> [RemoteRenderImage]

    private let baseURL: URL
    private let isHosted: Bool
    /// The bearer token for one request, empty to send none.
    private let token: @Sendable () async throws -> String
    private let model: String?
    private let renderHandler: RenderHandler
    /// The public key Sill's database wants next to the session token.
    private let apiKey: String

    public init(
        baseURL: URL, token: String, model: String? = nil,
        renderHandler: @escaping RenderHandler
    ) {
        self.baseURL = baseURL
        isHosted = false
        self.token = { token }
        self.model = model
        apiKey = ""
        self.renderHandler = renderHandler
    }

    /// Sill's own server. `functionsURL` is the edge functions root, and
    /// `accessToken` returns this device's current session token.
    public init(
        functionsURL: URL, apiKey: String = "", accessToken: @escaping @Sendable () async throws -> String,
        renderHandler: @escaping RenderHandler
    ) {
        baseURL = functionsURL
        isHosted = true
        token = accessToken
        model = nil
        self.apiKey = apiKey
        self.renderHandler = renderHandler
    }

    public func generate(
        request: ChatRequest, sizes: [WidgetSize], existing: WidgetDesign?,
        onEvent: @escaping @Sendable (RemoteGenerationEvent) async -> Void
    ) async throws -> SampleWidgetGeneration.Result {
        let connection = Connection()
        return try await stoppingOnCancel(request) {
            do {
                let result = try await stream(
                    asking: request, sizes: sizes, existing: existing, connection: connection, onEvent: onEvent
                )
                // It arrived, so nothing has to wait for this phone.
                if let id = request.buildID { Task { try? await endBuild(id, stop: false) } }
                return result
            } catch let lost where !Task.isCancelled && Self.isLostConnection(lost) {
                // iOS closes the connection while Sill is away. The server went on.
                guard request.buildID != nil, await connection.isOpen else { throw lost }
                do {
                    return try await waitForBuild(request, existing: existing, onEvent: onEvent)
                } catch is KeptBuildError {
                    throw lost
                }
            }
        }
    }

    public func resume(
        request: ChatRequest, existing: WidgetDesign?,
        onEvent: @escaping @Sendable (RemoteGenerationEvent) async -> Void
    ) async throws -> SampleWidgetGeneration.Result {
        try await stoppingOnCancel(request) {
            try await waitForBuild(request, existing: existing, onEvent: onEvent)
        }
    }

    /// Whether the server accepted the build before the connection was lost.
    private actor Connection {
        private(set) var isOpen = false
        func open() { isOpen = true }
    }

    static func isLostConnection(_ error: Error) -> Bool {
        if let error = error as? URLError { return error.code != .cancelled }
        return error as? BridgeGenerationError == .missingDesign
    }

    /// Hanging up no longer ends a build, so Stop has to say so. It also puts
    /// errors in the words of the server that was asked.
    private func stoppingOnCancel(
        _ request: ChatRequest, _ work: () async throws -> SampleWidgetGeneration.Result
    ) async throws -> SampleWidgetGeneration.Result {
        do {
            return try await work()
        } catch {
            if Task.isCancelled {
                // Not part of the cancelled task, or it would never be sent.
                if let id = request.buildID { Task.detached { try? await endBuild(id, stop: true) } }
                throw CancellationError()
            }
            if let error = error as? URLError {
                if error.code == .cancelled { throw CancellationError() }
                if isHosted { throw HostedGenerationError.unreachable }
                throw BridgeGenerationError.unreachable
            }
            if isHosted, let error = error as? BridgeGenerationError { throw HostedGenerationError(error) }
            throw error
        }
    }

    /// Asks every few seconds until the build is over. These go to the database
    /// and not to a server function, so waiting costs nothing.
    private func waitForBuild(
        _ request: ChatRequest, existing: WidgetDesign?,
        onEvent: @escaping @Sendable (RemoteGenerationEvent) async -> Void
    ) async throws -> SampleWidgetGeneration.Result {
        guard let id = request.buildID else { throw KeptBuildError.gone }
        await onEvent(.step(id: "design", label: "Finishing your widget", status: .running))
        var failures = 0
        while true {
            try Task.checkCancellation()
            do {
                let data = try await call("read_build", ["p_build": id.uuidString.lowercased()])
                guard let build = KeptBuild(data) else { throw KeptBuildError.gone }
                if !build.isWaiting {
                    var reader = EventReader(isHosted: isHosted)
                    for text in build.events {
                        guard let event = RemoteGenerationEvent.parse(text) else { continue }
                        if reader.read(event) { await onEvent(event) }
                    }
                    guard reader.hasOutcome else { throw KeptBuildError.gone }
                    return try reader.result(request: request, existing: existing)
                }
                failures = 0
            } catch let error as URLError where error.code != .cancelled {
                // The network needs a moment after Sill comes back.
                failures += 1
                if failures >= 20 { throw error }
            } catch HostedGenerationError.unreachable {
                // The session is still loading right after launch.
                failures += 1
                if failures >= 20 { throw HostedGenerationError.unreachable }
            }
            try await Task.sleep(for: .seconds(3))
        }
    }

    private func endBuild(_ id: UUID, stop: Bool) async throws {
        _ = try await call("end_build", ["p_build": id.uuidString.lowercased(), "p_stop": stop])
    }

    /// The database on Sill's server, or the bridge's stand-in for it.
    func keptBuildURL(_ name: String) -> URL {
        guard isHosted else { return baseURL.appendingPathComponent("api/\(name)") }
        return baseURL.deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("rest/v1/rpc/\(name)")
    }

    private func call(_ name: String, _ body: [String: Any]) async throws -> Data {
        var request = URLRequest(url: keptBuildURL(name))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !apiKey.isEmpty { request.setValue(apiKey, forHTTPHeaderField: "apikey") }
        try await authorize(&request)
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.timeoutInterval = 15
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        // A server that is briefly down is worth another try.
        if status >= 500 { throw URLError(.badServerResponse) }
        guard (200..<300).contains(status) else { throw KeptBuildError.gone }
        return data
    }

    /// Collects what a build ends with, live or fetched afterwards.
    struct EventReader {
        let isHosted: Bool
        private var design: WidgetDesign?
        private var failure: Error?
        private var progress = BuildProgress()
        private var credit: String?

        init(isHosted: Bool) { self.isHosted = isHosted }

        var hasOutcome: Bool { design != nil || failure != nil }

        /// False for an event the chat should not see.
        mutating func read(_ event: RemoteGenerationEvent) -> Bool {
            progress.apply(event)
            switch event {
            case .done(let data, let ok):
                if ok, let decoded = try? JSONDecoder().decode(WidgetDesign.self, from: data) { design = decoded }
            case .picture(_, let by):
                credit = by
            case .ask(let question, let options, let connectorID):
                failure = ChatQuestion(text: question, options: options, connectorID: connectorID)
            case .error(let message):
                failure = BridgeGenerationError.remote(message)
                // The hosted server sends codes. The thrown error has the words.
                return !isHosted
            default:
                break
            }
            return true
        }

        func result(request: ChatRequest, existing: WidgetDesign?) throws -> SampleWidgetGeneration.Result {
            if let failure { throw failure }
            guard let design else { throw BridgeGenerationError.missingDesign }
            if let existing, let reply = LocalBridgeGenerationService.sizeReply(existing: existing, design: design, prompt: request.prompt) {
                return .init(design: design, reply: reply)
            }
            return SampleWidgetGeneration.Result(
                design: design,
                reply: BuildReply.text(design: design, isEdit: existing != nil, missing: progress.missing, note: progress.note, pictureCredit: credit)
            )
        }
    }

    /// Where a new widget or a change is sent.
    func generationPath(isEdit: Bool) -> String {
        guard isHosted else { return "api/generate" }
        return isEdit ? "edit-widget" : "generate-widget"
    }

    private func authorize(_ request: inout URLRequest) async throws {
        let token = try await self.token()
        // The personal bridge requires its token for generation and render-back.
        if !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
    }

    private func stream(
        asking chat: ChatRequest, sizes: [WidgetSize], existing: WidgetDesign?, connection: Connection,
        onEvent: @escaping @Sendable (RemoteGenerationEvent) async -> Void
    ) async throws -> SampleWidgetGeneration.Result {
        let mode = existing == nil ? "create" : "edit"
        let payload = try encodeBody(mode: mode, chat: chat, sizes: sizes, existing: existing)
        var request = URLRequest(url: baseURL.appendingPathComponent(generationPath(isEdit: existing != nil)))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        try await authorize(&request)
        request.httpBody = payload
        request.timeoutInterval = 600

        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw BridgeGenerationError.badResponse
        }
        guard http.statusCode == 200 else {
            throw BridgeGenerationError.httpStatus(http.statusCode)
        }
        await connection.open()

        var splitter = SSEEventSplitter()
        var reader = EventReader(isHosted: isHosted)

        for try await chunk in bytes {
            try Task.checkCancellation()
            let payloads = splitter.append(Data([chunk]))
            for text in payloads {
                guard let event = RemoteGenerationEvent.parse(text) else { continue }
                let isShown = reader.read(event)
                if case .renderRequest(let id, let designData, let renderSizes, let web) = event {
                    await onEvent(event)
                    let images = await renderHandler(designData, renderSizes, web)
                    // The review is a bonus: lost pictures must not lose the widget.
                    do {
                        try await postRenderBack(id: id, images: images)
                    } catch {
                        try? await postRenderBack(id: id, images: images)
                    }
                    continue
                }
                if case .penRequest(let id, let job) = event {
                    await onEvent(event)
                    let answer = await PenReview.run(job)
                    do {
                        try await postRenderBack(id: id, images: answer.images, report: answer.report)
                    } catch {
                        try? await postRenderBack(id: id, images: answer.images, report: answer.report)
                    }
                    continue
                }
                if isShown { await onEvent(event) }
            }
        }

        return try reader.result(request: chat, existing: existing)
    }

    static let extraLargeUnavailable = "Extra Large needs iOS 27 and the newest version of Sill."

    /// The reply to a size request, or nil for any other change.
    static func sizeReply(existing: WidgetDesign, design: WidgetDesign, prompt: String) -> String? {
        let added = WidgetSize.allCases.filter { existing.layouts[$0] == nil && design.layouts[$0] != nil }
        if !added.isEmpty {
            let skipped = (SampleWidgetGeneration.requestedSizes(prompt) ?? []).contains { design.layouts[$0] == nil && !$0.isAvailable }
            return "I added \(added.map(\.title).joined(separator: " and ")). Open the preview to switch sizes."
                + (skipped ? " " + extraLargeUnavailable : "")
        }
        // Lock Screen choices never leave the phone, so the design comes back
        // without them. That alone is not a change.
        var sent = existing
        sent.lockScreen = design.lockScreen
        guard sent == design, let requested = SampleWidgetGeneration.requestedSizes(prompt),
              requested.allSatisfy({ existing.layouts[$0] != nil || !$0.isAvailable }) else { return nil }
        if requested.contains(where: { existing.layouts[$0] == nil }) { return extraLargeUnavailable }
        return "Those sizes are already in the preview."
    }

    func encodeBody(
        mode: String, chat: ChatRequest, sizes: [WidgetSize], existing: WidgetDesign?
    ) throws -> Data {
        let noConnectors = chat.isOnboarding == true || chat.onboardingPreview == true
        var object: [String: Any] = [
            "mode": mode,
            "prompt": chat.prompt,
            "answers": chat.answers.map { answer in
                var fields = ["question": answer.question, "answer": answer.answer]
                if !noConnectors { fields["sampleConnectorId"] = answer.sampleConnectorID }
                return fields
            },
            "canAsk": true,
            // What this build understands, so an older one never gets it.
            "supports": [noConnectors ? "noConnectors" : "connectorCards", "fonts", "pictures", "art", "renders", "fineCharts", "pen"] + (WidgetSize.extraLarge.isAvailable ? ["extraLarge"] : []),
            "sizes": sizes.map(\.rawValue),
            // "Today" in a request means the user's day, not the server's.
            "timeZone": TimeZone.current.identifier,
        ]
        if let id = chat.buildID { object["buildID"] = id.uuidString.lowercased() }
        if isHosted, chat.onboardingPreview == true { object["onboardingPreview"] = true }
        if let model, !model.isEmpty { object["model"] = model }
        if let picture = chat.picture {
            object["picture"] = ["colors": picture.colors, "shape": picture.shape] as [String: Any]
        }
        if var existing {
            existing.lockScreen = nil
            let data = try JSONEncoder().encode(existing)
            object["earlier"] = chat.earlier
            object["current"] = try JSONSerialization.jsonObject(with: data)
        }
        return try JSONSerialization.data(withJSONObject: object)
    }

    private func postRenderBack(id: String, images: [RemoteRenderImage], report: PenReport? = nil) async throws {
        var request = URLRequest(url: baseURL.appendingPathComponent(isHosted ? "render-back" : "api/render-back"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        try await authorize(&request)
        let encoder = JSONEncoder()
        // Base64 slashes must stay single bytes for the render budget.
        encoder.outputFormatting = .withoutEscapingSlashes
        request.httpBody = try encoder.encode(RemoteRenderBack(id: id, images: images, report: report))
        request.timeoutInterval = 30
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw BridgeGenerationError.renderBackFailed((response as? HTTPURLResponse)?.statusCode)
        }
    }
}

public enum BridgeGenerationError: Error, LocalizedError, Equatable, Sendable {
    case badResponse
    case unreachable
    case httpStatus(Int)
    case remote(String)
    case missingDesign
    case renderBackFailed(Int?)

    public var errorDescription: String? {
        switch self {
        case .badResponse:
            return "The bridge did not answer. Is it running?"
        case .unreachable:
            return "Sill lost the connection to your PC. Check that the PC and Tailscale are on, then try again."
        case .httpStatus(401):
            return "The bridge code is missing or wrong. Enter the current one in Settings, Developer."
        case .httpStatus(409):
            return "Another widget is still being built. Try again when it is done."
        case .httpStatus(let status):
            return "The bridge returned an error (\(status)). Try again."
        case .remote(let message):
            // A server code, such as generation_failed, is not for people.
            return message.contains(" ") ? message : "Something went wrong while making this widget. Try again."
        case .missingDesign:
            return "The bridge finished without a design. Try again."
        case .renderBackFailed:
            return "The bridge could not accept the render. Try again."
        }
    }
}

/// What went wrong on Sill's own server, in words for the person using it.
public enum HostedGenerationError: Error, LocalizedError, Equatable, Sendable {
    case unreachable
    case needsPlan
    case busy
    case failed

    init(_ error: BridgeGenerationError) {
        switch error {
        case .unreachable: self = .unreachable
        case .httpStatus(402), .httpStatus(403): self = .needsPlan
        case .httpStatus(429): self = .busy
        default: self = .failed
        }
    }

    public var errorDescription: String? {
        switch self {
        case .unreachable:
            return "Sill couldn't be reached. Check your connection, then try again."
        case .needsPlan:
            return "Sill couldn't find an active plan for this iPhone. Check your plan in Settings, then try again."
        case .busy:
            return "That's a lot of widgets at once. Wait a minute, then try again."
        case .failed:
            return "Something went wrong while making this widget. Try again."
        }
    }
}

public struct SampleGenerationService: WidgetGenerating {
    public typealias SampleProvider = @Sendable (SampleWidgetGeneration.SampleKind) -> WidgetDesign?

    private let sampleProvider: SampleProvider

    public init(sampleProvider: @escaping SampleProvider) {
        self.sampleProvider = sampleProvider
    }

    public func generate(
        prompt: String, sizes: [WidgetSize], existing: WidgetDesign?,
        now: Date, calendar: Calendar
    ) -> SampleWidgetGeneration.Result? {
        if let existing {
            if let requested = SampleWidgetGeneration.requestedSizes(prompt) {
                let absent = requested.filter { existing.layout(for: $0) == nil }
                let missing = absent.filter(\.isAvailable)
                if missing.isEmpty, !absent.isEmpty {
                    return .init(design: existing, reply: LocalBridgeGenerationService.extraLargeUnavailable)
                }
                guard !missing.isEmpty else {
                    return .init(design: existing, reply: "Those sizes are already in the preview.")
                }
                // Only borrow a bundled layout when its sibling layouts match.
                for kind in SampleWidgetGeneration.SampleKind.allCases {
                    guard let sample = sampleProvider(kind),
                          existing.layouts.allSatisfy({ sample.layouts[$0.key] == $0.value }),
                          missing.allSatisfy({ sample.layouts[$0] != nil }) else { continue }
                    var design = existing
                    for size in missing { design.layouts[size] = sample.layouts[size] }
                    return .init(design: design, reply: "I added \(missing.map(\.title).joined(separator: " and ")). Open the preview to switch sizes."
                        + (missing == absent ? "" : " " + LocalBridgeGenerationService.extraLargeUnavailable))
                }
                return .init(design: existing, reply: "This widget needs the live generator to add a size.")
            }
            return SampleWidgetGeneration.refine(existing, prompt: prompt)
        }
        guard let sample = sampleProvider(SampleWidgetGeneration.sampleKind(for: prompt)) else {
            return nil
        }
        return SampleWidgetGeneration.build(
            prompt: prompt, sample: sample, sizes: sizes, now: now, calendar: calendar
        )
    }
}
