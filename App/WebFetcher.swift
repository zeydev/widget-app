import AppConfigKit
import DataKit
import Foundation
import SharedStore
import WidgetCore

extension Notification.Name {
    static let sillWebDidRefresh = Notification.Name("sill.webDidRefresh")
}

extension URLSessionWebClient {
    /// The app's client also reads from the tester's own PC, see `bridgeHost`.
    init() {
        #if DEBUG || SILL_TESTFLIGHT
        self.init(bridgeHost: BridgeSettings.effectiveURL(configured: (try? AppConfig.load())?.generationBaseURL)?.host)
        #else
        self.init(bridgeHost: nil)
        #endif
    }
}

@MainActor
final class WebFetcher {
    private let store: LocalStore
    private let appGroup: String?
    private let client: TimeoutWebClient
    private var isRefreshing = false
    private var refreshAgainRequested = false

    init(
        store: LocalStore,
        appGroup: String?,
        client: TimeoutWebClient = TimeoutWebClient(client: URLSessionWebClient(), timeout: 10)
    ) {
        self.store = store
        self.appGroup = appGroup
        self.client = client
    }

    func webRequests() -> [WebFetchRequest] {
        let widgets = (try? store.fetchAll(SavedWidget.self)) ?? []
        // One store read per refresh: the due check per widget reads its
        // own snapshot through this single value.
        let snapshotStore = WebSnapshotStore(appGroup: appGroup)
        let now = Date.now
        return widgets.compactMap { widget in
            guard let design = try? JSONDecoder().decode(
                WidgetDesign.self, from: Data(widget.designJSON.utf8)
            ), let web = design.bindings?.web
            else { return nil }
            guard WebFetchDue.isDue(
                snapshot: snapshotStore?.read(id: widget.id),
                refreshMinutes: web.refreshMinutes,
                now: now
            ) else { return nil }
            return WebFetchRequest(
                widgetID: widget.id,
                url: web.url,
                mappings: web.mappings,
                refreshMinutes: web.refreshMinutes
            )
        }
    }

    @discardableResult
    func refreshAll() async -> WebRefreshReport? {
        if isRefreshing {
            refreshAgainRequested = true
            return nil
        }
        isRefreshing = true
        defer { isRefreshing = false }
        var succeeded: Set<String> = []
        var failed: Set<String> = []
        var anyRun = false
        func accumulate(_ report: WebRefreshReport?) {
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
        return WebRefreshReport(
            succeededWidgetIDs: succeeded.sorted(),
            failedWidgetIDs: failed.subtracting(succeeded).sorted()
        )
    }

    private func runRefreshOnce() async -> WebRefreshReport? {
        guard let snapshotStore = WebSnapshotStore(appGroup: appGroup) else { return nil }
        let coordinator = WebFetchCoordinator(
            store: snapshotStore, client: client, source: "web"
        )
        let report = await coordinator.refresh(requests: webRequests())
        if !report.succeededWidgetIDs.isEmpty {
            WidgetBridge.reload()
        }
        NotificationCenter.default.post(name: .sillWebDidRefresh, object: nil)
        return report
    }

    /// One throwaway fetch for the widget detail Test fetch button,
    /// through this fetcher's timeout-wrapped client.
    func testFetch(url: String, mappings: [String: String]) async throws -> WebSnapshotValues {
        try await client.fetchWeb(url: url, mappings: mappings)
    }

    /// The same throwaway fetch, for callers (such as widget detail)
    /// that hold no WebFetcher instance and so no store.
    static func testFetch(url: String, mappings: [String: String]) async throws -> WebSnapshotValues {
        try await TimeoutWebClient(client: URLSessionWebClient(), timeout: 10)
            .fetchWeb(url: url, mappings: mappings)
    }
}

extension WebSnapshotValues {
    /// The WidgetCore fields for one render: each fetched WebJSONValue
    /// mapped case by case to WidgetCore's JSONValue, which is the shape
    /// WidgetContext.make(web:) takes.
    var widgetCoreFields: [String: JSONValue] {
        fields.mapValues(\.widgetCoreValue)
    }
}

private extension WebJSONValue {
    var widgetCoreValue: JSONValue {
        switch self {
        case .null: .null
        case let .bool(value): .bool(value)
        case let .number(value): .number(value)
        case let .string(value): .string(value)
        case let .array(value): .array(value.map(\.widgetCoreValue))
        case let .object(value): .object(value.mapValues(\.widgetCoreValue))
        }
    }
}
