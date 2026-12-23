import DataKit
import Foundation
import MusicKit
import SharedStore
import WidgetCore

extension Notification.Name {
    static let sillMusicDidRefresh = Notification.Name("sill.musicDidRefresh")
}

/// Apple Music listening read with MusicKit, read-only. Never prompts:
/// the only prompt path is the UXKit PermissionPrimer
/// (`MusicAuthorization.request()`). A denied or not-yet-asked
/// authorization returns values with that status (so the widget stops
/// showing songs), never guessed songs. A thrown request (no network,
/// no Apple Music subscription for the recently played endpoint) is an
/// unexpected failure: the coordinator keeps the last values.
///
/// Modes: `recent` is recently played songs, newest first. MusicKit has
/// no public heavy rotation request (`MusicPersonalRecommendationsRequest`
/// is recommendations, not heavy rotation), so `heavyRotation` is the
/// user's library songs sorted by play count, most played first.
// VERIFY: MusicAuthorization.currentStatus and Status cases on iOS 17.
// VERIFY: MusicRecentlyPlayedRequest<Song>() with `limit` and
// `response().items` on iOS 17 (iOS 16+ per docs). It reads the Apple
// Music API, so it needs the MusicKit App Service on the App ID.
// VERIFY: MusicLibraryRequest<Song>() with `limit`,
// `sort(by: \.playCount, ascending: false)` (LibrarySongSortProperties)
// and `response().items` on iOS 17.
// VERIFY: Song.title (String), .artistName (String), .albumTitle (String?).
struct MusicKitClient: MusicClient {
    func fetchMusic(mode: String, now: Date) async throws -> MusicSnapshotValues {
        switch MusicAuthorization.currentStatus {
        case .authorized:
            break
        case .denied, .restricted:
            return MusicSnapshotValues(mode: mode, status: MusicStatusValue.denied)
        case .notDetermined:
            return MusicSnapshotValues(mode: mode, status: MusicStatusValue.unavailable)
        @unknown default:
            return MusicSnapshotValues(mode: mode, status: MusicStatusValue.unavailable)
        }

        let songs: [Song]
        switch mode {
        case "heavyRotation":
            var request = MusicLibraryRequest<Song>()
            request.limit = MusicSnapshotValues.maxItems
            request.sort(by: \.playCount, ascending: false)
            let response = try await request.response()
            songs = Array(response.items)
        default:
            var request = MusicRecentlyPlayedRequest<Song>()
            request.limit = MusicSnapshotValues.maxItems
            // The Apple Music API needs a subscription and the app service.
            // The library on this iPhone also knows when a song last played.
            if let response = try? await request.response(), !response.items.isEmpty {
                songs = Array(response.items)
            } else {
                songs = try await Self.lastPlayedInLibrary()
            }
        }

        let items = songs.prefix(MusicSnapshotValues.maxItems).map { song in
            MusicSnapshotItem(
                title: song.title,
                artist: song.artistName.isEmpty ? nil : song.artistName,
                album: (song.albumTitle?.isEmpty ?? true) ? nil : song.albumTitle
            )
        }
        return MusicSnapshotValues(mode: mode, items: Array(items), status: MusicStatusValue.ok)
    }

    private static func lastPlayedInLibrary() async throws -> [Song] {
        var request = MusicLibraryRequest<Song>()
        request.limit = MusicSnapshotValues.maxItems
        request.sort(by: \.lastPlayedDate, ascending: false)
        return try await request.response().items.filter { $0.lastPlayedDate != nil }
    }
}

@MainActor
final class MusicFetcher {
    private let store: LocalStore
    private let appGroup: String?
    private let client: MusicKitClient
    private var isRefreshing = false
    private var refreshAgainRequested = false

    init(
        store: LocalStore,
        appGroup: String?,
        client: MusicKitClient = MusicKitClient()
    ) {
        self.store = store
        self.appGroup = appGroup
        self.client = client
    }

    func musicRequests() -> [MusicFetchRequest] {
        let widgets = (try? store.fetchAll(SavedWidget.self)) ?? []
        return widgets.compactMap { widget in
            guard let design = try? JSONDecoder().decode(
                WidgetDesign.self, from: Data(widget.designJSON.utf8)
            ), let binding = design.bindings?.music
            else { return nil }
            return MusicFetchRequest(widgetID: widget.id, mode: binding.mode)
        }
    }

    @discardableResult
    func refreshAll() async -> MusicRefreshReport? {
        if isRefreshing {
            refreshAgainRequested = true
            return nil
        }
        isRefreshing = true
        defer { isRefreshing = false }
        var succeeded: Set<String> = []
        var failed: Set<String> = []
        var anyRun = false
        func accumulate(_ report: MusicRefreshReport?) {
            guard let report else { return }
            anyRun = true
            succeeded.formUnion(report.succeededWidgetIDs)
            failed.formUnion(report.failedWidgetIDs)
        }
        accumulate(await runRefreshOnce())
        while refreshAgainRequested {
            refreshAgainRequested = false
            accumulate(await runRefreshOnce())
        }
        guard anyRun else { return nil }
        return MusicRefreshReport(
            succeededWidgetIDs: succeeded.sorted(),
            failedWidgetIDs: failed.subtracting(succeeded).sorted()
        )
    }

    private func runRefreshOnce() async -> MusicRefreshReport? {
        guard let snapshotStore = MusicSnapshotStore(appGroup: appGroup) else { return nil }
        let coordinator = MusicFetchCoordinator(
            store: snapshotStore, client: client, source: "musickit"
        )
        let requests = musicRequests()
        guard !requests.isEmpty else { return nil }
        let report = await coordinator.refresh(requests: requests)
        if !report.succeededWidgetIDs.isEmpty {
            WidgetBridge.reload()
        }
        NotificationCenter.default.post(name: .sillMusicDidRefresh, object: nil)
        return report
    }
}

extension WidgetMusicSnapshot {
    /// Duplicated in Widget/SillWidgets.swift, which cannot import the app
    /// target. Keep the two copies in sync.
    var contextData: MusicContextData? {
        guard let values else { return nil }
        return MusicContextData(
            items: values.displayItems.map {
                MusicItemContextData(title: $0.title, artist: $0.artist, album: $0.album)
            },
            status: values.status
        )
    }
}
