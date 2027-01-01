import DataKit
import Foundation
import Observation
import SharedStore
import UIKit
import WidgetCore

/// Keeps the library the same on every device signed in to one iCloud account.
/// There is no Sill account and nothing goes to Sill's server: DataKit merges
/// the local store with a folder in the person's own iCloud Drive.
///
/// Off unless the build turns it on (see `docs/setup/icloud.md`), and harmless
/// without iCloud: the local store is complete on its own.
@MainActor
@Observable
final class SillCloudSync {
    enum Status: Equatable {
        /// iCloud is signed out, or iCloud Drive is off for Sill.
        case off
        case syncing
        /// Records and photos still on their way.
        case waiting(Int)
        case upToDate
        /// Everything else is in place, but these photos are neither here nor
        /// in iCloud. The device that has them may not have sent them yet.
        case missingPhotos(Int)
        /// Something could not be read or written. It is tried again.
        case failed
    }

    private(set) var status = Status.off
    /// Damaged, or made with a newer Sill. Left alone.
    private(set) var skipped = 0

    /// Writes what open chats hold, before a pass reads the store.
    @ObservationIgnored var flushChats: @MainActor () -> Void = {}
    /// Another account's library is about to show. Open chats belong to the old one.
    @ObservationIgnored var closeChats: @MainActor () -> Void = {}

    @ObservationIgnored private let library: WidgetLibrary
    @ObservationIgnored private let device: String
    /// Decides whose library is shown.
    @ObservationIgnored private let accounts: FolderAccountSession
    /// Parts of this account from before a restore, already sent.
    @ObservationIgnored private var sentAside: Set<String> = []
    @ObservationIgnored private var query: NSMetadataQuery?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var scheduled: Task<Void, Never>?
    @ObservationIgnored private var isRunning = false
    @ObservationIgnored private var runAgain = false
    @ObservationIgnored private var closing = UIBackgroundTaskIdentifier.invalid

    /// Quick changes, such as typing, go out together.
    private static let delay: Duration = .seconds(2)

    /// Nil when this build has no iCloud, or iOS cannot name this device yet.
    init?(library: WidgetLibrary) {
        // Before anything reads the store, and even with sync off, so the first
        // screen shows the library that was last in use.
        guard let accounts = try? FolderAccountSession(store: library.store) else { return nil }
        // It is not known whose widgets the Home Screen still shows.
        if accounts.accounts == nil { library.hidePublished() }
        guard Bundle.main.object(forInfoDictionaryKey: "SillCloudSync") as? Bool == true,
              let device = UIDevice.current.identifierForVendor?.uuidString.lowercased() else { return nil }
        self.library = library
        self.device = device
        self.accounts = accounts
        followAccount()
    }

    /// Begins syncing. Called once the library is on screen, so a first run
    /// finishes its onboarding first.
    func start() {
        guard query == nil else { return }
        library.onStored = { [weak self] in self?.request() }
        let query = NSMetadataQuery()
        query.searchScopes = [NSMetadataQueryUbiquitousDataScope]
        query.predicate = NSPredicate(format: "%K LIKE '*.j*'", NSMetadataItemFSNameKey)
        for name in [Notification.Name.NSMetadataQueryDidFinishGathering, .NSMetadataQueryDidUpdate] {
            observe(name, object: query)
        }
        observers.append(NotificationCenter.default.addObserver(
            forName: .NSUbiquityIdentityDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkAccount() }
        })
        // Also what tells iOS to fetch the folder's newest state.
        query.start()
        self.query = query
        request(after: .zero)
    }

    private func observe(_ name: Notification.Name, object: Any?) {
        observers.append(NotificationCenter.default.addObserver(forName: name, object: object, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.request() }
        })
    }

    /// The account may have changed. Hides the other one's library at once and
    /// does not wait for the folder. Also called when Sill comes to the front.
    func checkAccount() {
        guard query != nil else { return }
        followAccount()
        request()
    }

    /// Runs a pass soon. Requests until then share it.
    func request(after delay: Duration = SillCloudSync.delay) {
        guard query != nil else { return }
        if delay == .zero { scheduled?.cancel() } else if scheduled != nil { return }
        scheduled = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.scheduled = nil
            await self?.run()
        }
    }

    /// Sill is closing: hands over the last changes while iOS still allows it.
    func finishBeforeClosing() {
        guard query != nil, closing == .invalid else { return }
        closing = UIApplication.shared.beginBackgroundTask(withName: "Save to iCloud") { [weak self] in
            MainActor.assumeIsolated { self?.endClosing() }
        }
        Task {
            // A pass that already runs may have read the store too early.
            while isRunning, closing != .invalid { try? await Task.sleep(for: .milliseconds(100)) }
            await run()
            endClosing()
        }
    }

    private func endClosing() {
        guard closing != .invalid else { return }
        UIApplication.shared.endBackgroundTask(closing)
        closing = .invalid
    }

    // MARK: One pass

    private func run() async {
        // Before anything that can wait or fail, also while a pass is running.
        guard followAccount() else { return }
        guard !isRunning else {
            runAgain = true
            return
        }
        isRunning = true
        defer {
            isRunning = false
            if runAgain {
                runAgain = false
                request()
            }
        }
        guard let token = Self.token else {
            status = .off
            return
        }
        // Can take a while the first time, and must not run on the main thread.
        // Nil also means this build is not set up for iCloud.
        let container = await Task.detached { FileManager.default.url(forUbiquityContainerIdentifier: nil) }.value
        let files = container.map { FolderFiles.iCloud(container: $0) }
        do {
            let found = try await Task.detached { try files?.marks() }.value
            guard token.isCurrent else { throw CancellationError() }
            // Decides whose library this is before anything is read or sent.
            guard try follow(token, marks: found), let files, let marks = found,
                  let accounts = self.accounts.accounts, let mark = accounts.activeMark else {
                status = .off
                return
            }
            flushChats()
            if status != .upToDate { status = .syncing }
            let owner = accounts.activeOwner
            try await Task.detached {
                guard token.isCurrent else { throw CancellationError() }
                try files.addMark(mark)
            }.value
            // Once per launch: changes from before this account was proven.
            for aside in self.accounts.setAside(marks: marks) where !sentAside.contains(aside) {
                let report = try await pass(files, owner: aside, active: owner, token: token)
                if report.failed + report.waiting == 0, !report.needsAnotherPass { sentAside.insert(aside) }
            }
            let report = try await pass(files, owner: owner, active: owner, token: token)
            guard library.store.ownerId == owner else { return }
            show(report)
        } catch is CancellationError {
            runAgain = true
        } catch {
            status = .failed
        }
    }

    private func pass(_ files: FolderFiles, owner: String, active: String, token: Token) async throws -> FolderReport {
        let store = library.store
        let sync = FolderSync(
            store: store, files: files, kinds: Self.kinds, assets: Self.assets(appGroup: library.appGroup),
            owner: owner, device: device, isCurrent: { token.isCurrent && store.ownerId == active }
        )
        return try await Task.detached(priority: .utility) { try sync.run() }.value
    }

    private func show(_ report: FolderReport) {
        if report.needsAnotherPass { runAgain = true }
        skipped = report.skipped.count
        if report.failed > 0 {
            status = .failed
        } else if report.waiting + report.waitingPhotos > 0 {
            status = .waiting(report.waiting + report.waitingPhotos)
        } else if !report.missingPhotos.isEmpty {
            status = .missingPhotos(report.missingPhotos.count)
        } else {
            status = .upToDate
        }
        guard report.changedAnything else { return }
        if report.newPhotos > 0 || report.changed[SavedWidget.kind] != nil {
            library.showSynced(report.changed[SavedWidget.kind] ?? [])
        }
        NotificationCenter.default.post(name: .sillChatDraftsDidChange, object: nil)
    }

    // MARK: Accounts

    /// iCloud's stand-in for whoever is signed in. It says only "same" or "different".
    private struct Token: @unchecked Sendable {
        let value: NSObject

        var isCurrent: Bool { SillCloudSync.token.map { $0.value.isEqual(value) } ?? false }
    }

    private nonisolated static var token: Token? {
        (FileManager.default.ubiquityIdentityToken as? NSObject).map(Token.init)
    }

    /// Shows the library of whoever is signed in now, without waiting for the
    /// folder. Signed out, or with iCloud Drive off, the library stays as it is.
    /// False when the change could not be remembered. The other account is
    /// hidden all the same, and the next pass tries again.
    @discardableResult
    private func followAccount() -> Bool {
        guard let token = Self.token else { return true }
        do {
            _ = try follow(token, marks: nil)
            return true
        } catch {
            status = .failed
            return false
        }
    }

    /// Only true allows syncing. Otherwise it is not certain whose folder this is.
    private func follow(_ token: Token, marks: Set<String>?) throws -> Bool {
        // An unreadable archive matches nobody. The mark then proves the account.
        let data = (try? NSKeyedArchiver.archivedData(withRootObject: token.value, requiringSecureCoding: false)) ?? Data()
        let before = library.store.ownerId
        // Before `start` nothing is on screen yet, and the app publishes itself.
        let isStarted = query != nil
        defer {
            if library.store.ownerId != before {
                // First, so the Home Screen lets go even if the next part cannot be read.
                library.hidePublished()
                if isStarted {
                    library.publish()
                    NotificationCenter.default.post(name: .sillChatDraftsDidChange, object: nil)
                }
            }
        }
        return try accounts.follow(
            identity: AnyHashable(token.value), token: data, device: device, marks: marks,
            isSame: { Self.unarchive($0)?.isEqual(token.value) == true },
            willSwitch: { if isStarted { closeChats() } }
        )
    }

    private static func unarchive(_ data: Data) -> NSObject? {
        // Its class is private to iOS, so secure coding cannot name it. The
        // data only ever comes from this app's own settings.
        guard let reader = try? NSKeyedUnarchiver(forReadingFrom: data) else { return nil }
        reader.requiresSecureCoding = false
        return reader.decodeObject(forKey: NSKeyedArchiveRootObjectKey) as? NSObject
    }

    // MARK: What travels

    private nonisolated static func assets(appGroup: String?) -> FolderAssets {
        let store = AssetStore(appGroup: appGroup)
        return FolderAssets(
            read: { store?.readAsset(id: $0) },
            write: { id, data in
                guard let store else { throw CocoaError(.fileNoSuchFile) }
                try store.writeAsset(id: id, jpeg: data)
            }
        )
    }

    /// Widgets with their versions, then unfinished chats. Everything else stays
    /// here: permissions, live values, previews, button state and build counts.
    private nonisolated static let kinds: [FolderKind] = [
        FolderKind(
            kind: SavedWidget.kind,
            related: .init(kind: WidgetVersion.kind, parentKey: "widgetId", orderKey: "createdAt", limit: 50),
            isReadable: { data in
                decode(SavedWidget.self, data).flatMap { design($0.designJSON) } != nil
            },
            merge: { older, newer in
                merge(older, newer) { (older: SavedWidget, newer: SavedWidget) in
                    var result = newer
                    if older.chat != nil || newer.chat != nil {
                        result.chat = WidgetChatTurn.joined(older: older.chat ?? [], newer: newer.chat ?? [])
                    }
                    return (result, nil)
                }
            },
            assetIDs: { rows in
                photos(rows.reduce(into: Set<String>()) { ids, row in
                    // A widget and its versions both keep the design under this name.
                    guard let json = decode(Designed.self, row)?.designJSON else { return }
                    ids.formUnion(design(json)?.referencedAssetIDs ?? [])
                })
            }
        ),
        FolderKind(
            kind: ChatDraft.kind,
            parent: .init(kind: SavedWidget.kind, key: "widgetID"),
            // The build set aside belongs to this device's allowance.
            deviceFields: ["reservation"],
            isReadable: { decode(ChatDraft.self, $0) != nil },
            // Another device would show a running build as one that failed, and
            // trying it again there would build it twice.
            isSettled: { decode(ChatDraft.self, $0)?.isBuilding != true },
            merge: { older, newer in
                merge(older, newer) { (older: ChatDraft, newer: ChatDraft) in
                    let joined = newer.joined(with: older)
                    return (joined.draft, joined.copy)
                }
            },
            assetIDs: { rows in
                photos(rows.reduce(into: Set<String>()) { $0.formUnion(decode(ChatDraft.self, $1)?.assetIDs ?? []) })
            }
        ),
    ]

    private struct Designed: Decodable { let designJSON: String }

    /// Only photos someone picked. Their ids are UUIDs, unlike the rotating
    /// album photo and music covers, which each device reads for itself.
    private nonisolated static func photos(_ ids: Set<String>) -> Set<String> {
        ids.filter { UUID(uuidString: $0) != nil }
    }

    private nonisolated static func design(_ json: String) -> WidgetDesign? {
        decode(WidgetDesign.self, Data(json.utf8))
    }

    private nonisolated static func decode<T: Decodable>(_ type: T.Type, _ data: Data) -> T? {
        try? JSONDecoder().decode(type, from: data)
    }

    private nonisolated static func merge<T: SyncRecord>(
        _ older: FolderPayload, _ newer: FolderPayload, _ join: (T, T) -> (T, extra: T?)
    ) -> FolderKind.Merged? {
        guard let older = try? older.decoded(T.self), let newer = try? newer.decoded(T.self) else { return nil }
        let (result, extra) = join(older, newer)
        guard let payload = try? FolderPayload(encoding: result) else { return nil }
        var extras: [String: FolderPayload] = [:]
        if let extra { extras[extra.id] = try? FolderPayload(encoding: extra) }
        return .init(payload, extras: extras)
    }
}

extension ChatDraft {
    func joined(with other: ChatDraft, keepsThisDesign: Bool = false) -> (draft: ChatDraft, copy: ChatDraft?) {
        joined(
            with: other, keepsThisDesign: keepsThisDesign,
            history: { WidgetChatTurn.joined(older: $0, newer: $1) }, stableID: FolderKind.stableID
        )
    }
}

extension WidgetChatTurn {
    /// Two versions of one transcript. An answered turn wins over one still waiting.
    static func joined(older: [WidgetChatTurn], newer: [WidgetChatTurn]) -> [WidgetChatTurn] {
        FolderKind.mergeHistory(older: older, newer: newer) { $1.reply == nil ? $0 : $1 }
    }
}
