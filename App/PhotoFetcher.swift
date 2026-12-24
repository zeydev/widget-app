import CoreLocation
import DataKit
import Foundation
import Photos
import SharedStore
import WidgetCore

extension Notification.Name {
    static let sillPhotoDidRefresh = Notification.Name("sill.photoDidRefresh")
}

enum PhotoFetchError: Error {
    case denied
    case noPhoto
    case encodeFailed
}

/// Picks one library photo for a mode and copies a downsampled JPEG into
/// the App Group asset store per widget. The asset write is per widget
/// inside `PhotoFetcher` because each widget needs its own file the
/// orphan sweep can keep or drop independently; `PhotoFetcher` encodes
/// and stores, this client only picks. The `PhotoClient` conformance is
/// for the protocol shape (test fakes); the fetcher never calls it.
struct PhotosLibraryClient: PhotoClient {
    // The fetcher replaces this with a per-widget encode; modes are
    // resolved here and the asset bytes come back via `data`.
    func fetchPhoto(mode: String) async throws -> PhotoSnapshotValues {
        // PhotoFetcher never routes through the coordinator's fetch:
        // each widget needs its own asset file, so the per-widget path
        // in PhotoFetcher.runRefreshOnce does the pick, encode and
        // write. This stub exists only so the protocol stays usable
        // with a fake in tests; reaching it is a programming error.
        throw PhotoFetchError.noPhoto
    }

    /// The picked asset's local identifier for a mode, or nil when the
    /// library has no photo for it. `excludeIDs` avoids re-picking the
    /// asset a widget already shows when the library has alternatives.
    static func pickAssetID(
        mode: String,
        excludeIDs: Set<String>,
        now: Date = .now
    ) -> String? {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(
            key: "creationDate", ascending: mode != "recent"
        )]
        let assets: PHFetchResult<PHAsset>
        switch mode {
        case "favourite":
            options.predicate = NSPredicate(format: "isFavorite == true")
            assets = PHAsset.fetchAssets(with: .image, options: options)
        case "onThisDay":
            // Month/day window around today, any year. The predicate is
            // expressed on creationDate via a calendar range is not
            // available as a format string, so fetch recent-ish assets
            // and filter in Swift below.
            assets = PHAsset.fetchAssets(with: .image, options: options)
            return pickOnThisDay(assets, excludeIDs: excludeIDs, now: now)
        case "recent":
            assets = PHAsset.fetchAssets(with: .image, options: options)
        default: // random
            assets = PHAsset.fetchAssets(with: .image, options: options)
        }
        guard assets.count > 0 else { return nil }
        let candidates = (0..<assets.count).compactMap { index -> String? in
            let asset = assets.object(at: index)
            // A screenshot is not a photo someone wants on the Home Screen, unless they made it a favourite.
            if mode != "favourite", asset.mediaSubtypes.contains(.photoScreenshot) { return nil }
            return excludeIDs.contains(asset.localIdentifier) ? nil : asset.localIdentifier
        }
        guard !candidates.isEmpty else { return nil }
        if mode == "recent" {
            return candidates.first
        }
        return candidates.randomElement()
    }

    private static func pickOnThisDay(
        _ assets: PHFetchResult<PHAsset>,
        excludeIDs: Set<String>,
        now: Date
    ) -> String? {
        let calendar = Calendar.current
        let month = calendar.component(.month, from: now)
        let day = calendar.component(.day, from: now)
        var candidates: [String] = []
        assets.enumerateObjects { asset, _, _ in
            guard let created = asset.creationDate else { return }
            let parts = calendar.dateComponents([.month, .day], from: created)
            if parts.month == month && parts.day == day,
               !asset.mediaSubtypes.contains(.photoScreenshot),
               !excludeIDs.contains(asset.localIdentifier) {
                candidates.append(asset.localIdentifier)
            }
        }
        return candidates.randomElement()
    }

    /// Downloads the picked asset at a bounded size and downsamples it
    /// with the shared `PhotoEncoding` ladder. Returns nil bytes when
    /// the download or encode fails.
    static func jpegData(forLocalIdentifier id: String) async -> Data? {
        let fetched = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil)
        guard let asset = fetched.firstObject else { return nil }
        let requestOptions = PHImageRequestOptions()
        requestOptions.deliveryMode = .highQualityFormat
        requestOptions.isNetworkAccessAllowed = true
        // VERIFY: PHImageManager.requestImageDataAndOrientation(for:options:resultHandler:)
        // returns image data plus an orientation; PhotoEncoding bakes
        // orientation via ImageIO thumbnails, so the raw bytes suffice.
        return await withCheckedContinuation { continuation in
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: requestOptions) { data, _, _, _ in
                guard let data else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: PhotoEncoding.downsampledJPEG(from: data))
            }
        }
    }

    static func creationDateAndPlace(forLocalIdentifier id: String) -> (Date?, String?) {
        let fetched = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil)
        guard let asset = fetched.firstObject else { return (nil, nil) }
        // Place names need a reverse geocode of the asset location; the
        // fetcher does that with CoreLocation when it has coordinates.
        // Here we only surface the date; place is filled by the fetcher.
        return (asset.creationDate, nil)
    }

    static func location(forLocalIdentifier id: String) -> CLLocationCoordinate2D? {
        let fetched = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil)
        guard let asset = fetched.firstObject, let location = asset.location else { return nil }
        return location.coordinate
    }

    /// Picks a photo for a mode and stores a small copy under `assetID`.
    static func copy(mode: String, to assetID: String, in assetStore: AssetStore) async throws -> PhotoSnapshotValues {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard status == .authorized || status == .limited else { throw PhotoFetchError.denied }
        guard let localID = pickAssetID(mode: mode, excludeIDs: []) else { throw PhotoFetchError.noPhoto }
        guard let jpeg = await jpegData(forLocalIdentifier: localID) else { throw PhotoFetchError.encodeFailed }
        // A cancelled load must not replace a newer photo.
        try Task.checkCancellation()
        try assetStore.writeAsset(id: assetID, jpeg: jpeg)
        let (takenAt, _) = creationDateAndPlace(forLocalIdentifier: localID)
        var place: String?
        if let coordinate = location(forLocalIdentifier: localID) {
            place = await reversePlaceName(coordinate)
        }
        return PhotoSnapshotValues(assetID: assetID, mode: mode, takenAt: takenAt, place: place)
    }

    private static func reversePlaceName(_ coordinate: CLLocationCoordinate2D) async -> String? {
        // VERIFY: CLGeocoder.reverseGeocodeLocation async API iOS 12+.
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        guard let placemarks = try? await CLGeocoder().reverseGeocodeLocation(location),
              let first = placemarks.first
        else { return nil }
        if let locality = first.locality, !locality.isEmpty { return locality }
        if let subLocality = first.subLocality, !subLocality.isEmpty { return subLocality }
        return first.administrativeArea
    }
}

@MainActor
final class PhotoFetcher {
    private let store: LocalStore
    private let appGroup: String?
    private var isRefreshing = false
    private var refreshAgainRequested = false

    init(store: LocalStore, appGroup: String?) {
        self.store = store
        self.appGroup = appGroup
    }

    func photoRequests() -> [PhotoFetchRequest] {
        let widgets = (try? store.fetchAll(SavedWidget.self)) ?? []
        return widgets.compactMap { widget in
            guard let design = try? JSONDecoder().decode(
                WidgetDesign.self, from: Data(widget.designJSON.utf8)
            ), let binding = design.bindings?.photos
            else { return nil }
            return PhotoFetchRequest(widgetID: widget.id, mode: binding.mode)
        }
    }

    @discardableResult
    func refreshAll() async -> PhotoRefreshReport? {
        if isRefreshing {
            refreshAgainRequested = true
            return nil
        }
        isRefreshing = true
        defer { isRefreshing = false }
        var succeeded: Set<String> = []
        var failed: Set<String> = []
        var anyRun = false
        func accumulate(_ report: PhotoRefreshReport?) {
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
        return PhotoRefreshReport(
            succeededWidgetIDs: succeeded.sorted(),
            failedWidgetIDs: failed.subtracting(succeeded).sorted()
        )
    }

    private func runRefreshOnce() async -> PhotoRefreshReport? {
        guard let snapshotStore = PhotoSnapshotStore(appGroup: appGroup),
              let assetStore = AssetStore(appGroup: appGroup)
        else { return nil }
        let requests = photoRequests()
        guard !requests.isEmpty else { return nil }

        // Per-widget fetch: the mode dedupe lives in the coordinator for
        // value recording, but each widget needs its own asset file, so
        // the pick+encode happens here per widget and only the snapshot
        // recording goes through the shared store helpers.
        var succeeded: [String] = []
        var failed: [String] = []
        for request in requests {
            if Task.isCancelled { break }
            do {
                let values = try await fetchAndStore(
                    widgetID: request.widgetID, mode: request.mode,
                    snapshotStore: snapshotStore, assetStore: assetStore
                )
                _ = values
                succeeded.append(request.widgetID)
            } catch {
                _ = try? snapshotStore.recordFailure(id: request.widgetID, at: .now)
                failed.append(request.widgetID)
            }
        }
        if !succeeded.isEmpty {
            WidgetBridge.reload()
        }
        NotificationCenter.default.post(name: .sillPhotoDidRefresh, object: nil)
        return PhotoRefreshReport(
            succeededWidgetIDs: succeeded.sorted(),
            failedWidgetIDs: failed.sorted()
        )
    }

    private func fetchAndStore(
        widgetID: String,
        mode: String,
        snapshotStore: PhotoSnapshotStore,
        assetStore: AssetStore
    ) async throws -> PhotoSnapshotValues {
        // Rotation exclusion needs the previous LIBRARY id, but the
        // snapshot's assetID is our own App Group id (`photo-<widget>`),
        // which never matches a library localIdentifier: excluding by
        // it silently did nothing, so `random` could re-pick the photo
        // already showing. The library id of the currently shown asset
        // is not stored, so exclusion is not possible from the snapshot
        // alone; the picker picks freely and rotation relies on the
        // library being large (a repeat is possible, never wrong).
        let values = try await PhotosLibraryClient.copy(
            mode: mode, to: "photo-\(DesignStore.component(widgetID))", in: assetStore
        )
        _ = try snapshotStore.recordSuccess(
            id: widgetID, values: values, at: .now, source: "photos"
        )
        return values
    }
}

extension WidgetPhotoSnapshot {
    var contextData: PhotoContextData? {
        guard let values, !values.assetID.isEmpty else { return nil }
        return PhotoContextData(
            assetID: values.assetID, mode: values.mode,
            takenAt: values.takenAt, place: values.place
        )
    }
}
