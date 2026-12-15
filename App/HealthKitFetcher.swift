import DataKit
import Foundation
import HealthKit
import SharedStore
import WidgetCore

extension Notification.Name {
    static let sillHealthDidRefresh = Notification.Name("sill.healthDidRefresh")
    static let sillHealthRefreshRequested = Notification.Name("sill.healthRefreshRequested")
}

enum HealthFetchError: Error {
    case unavailable
    case invalidResponse
    case notAuthorized
    case noData
}

// VERIFY: HealthKit type identifiers (.stepCount, .distanceWalkingRunning,
// .sleepAnalysis) and the query/predicate APIs below — HKStatisticsQuery with
// .cumulativeSum, HKQuery.predicateForSamples(withStart:end:options:),
// sumQuantity(), HKSampleQuery with HKSampleSortIdentifierEndDate and
// HKObjectQueryNoLimit — confirm against the iOS 17 HealthKit docs before
// relying on them.
//
// This fetcher never prompts the user. The only prompt path is the UXKit
// PermissionPrimer, shown from widget detail / settings before any fetch is
// requested. A metric whose sharing status is not authorized is skipped
// (its field stays nil); when no requested metric is authorized the fetch
// throws HealthFetchError.notAuthorized, and when at least one is authorized
// but nothing came back it throws HealthFetchError.noData. The coordinator
// records either as a failed attempt and keeps the prior snapshot.
struct HealthKitHealthClient: HealthClient {
    func fetchHealth(metrics: [HealthQueryMetric]) async throws -> HealthSnapshotValues {
        guard HKHealthStore.isHealthDataAvailable() else {
            throw HealthFetchError.unavailable
        }
        guard !metrics.isEmpty else { throw HealthFetchError.noData }

        // Resolve only the types this request asked for. Unrequested metrics
        // are never authorized and never queried.
        let stepType: HKQuantityType? = metrics.contains(.steps)
            ? HKQuantityType.quantityType(forIdentifier: .stepCount) : nil
        let distanceType: HKQuantityType? = metrics.contains(.distance)
            ? HKQuantityType.quantityType(forIdentifier: .distanceWalkingRunning) : nil
        let sleepType: HKCategoryType? = metrics.contains(.sleep)
            ? HKCategoryType.categoryType(forIdentifier: .sleepAnalysis) : nil
        if metrics.contains(.steps), stepType == nil { throw HealthFetchError.invalidResponse }
        if metrics.contains(.distance), distanceType == nil { throw HealthFetchError.invalidResponse }
        if metrics.contains(.sleep), sleepType == nil { throw HealthFetchError.invalidResponse }

        let healthStore = HKHealthStore()
        let now = Date()
        let calendar = Calendar.current
        var steps: Double?
        var distance: Double?
        var sleepMinutes: Double?
        var sleepAverageMinutes: Double?
        var sleepLabel: String?
        var authorizedMetrics: Set<HealthQueryMetric> = []

        // VERIFY: HKHealthStore.authorizationStatus(for:) and the
        // .sharingAuthorized case on iOS 17. Only an authorized metric is
        // queried; every other metric is skipped and stays nil, so a cold
        // launch or a background refresh can never produce a prompt.
        if let stepType, healthStore.authorizationStatus(for: stepType) == .sharingAuthorized {
            authorizedMetrics.insert(.steps)
            steps = try await todayTotal(
                type: stepType, unit: HKUnit.count(),
                store: healthStore, now: now, calendar: calendar
            )
        }
        if let distanceType, healthStore.authorizationStatus(for: distanceType) == .sharingAuthorized {
            authorizedMetrics.insert(.distance)
            distance = try await todayTotal(
                type: distanceType, unit: HKUnit.meter(),
                store: healthStore, now: now, calendar: calendar
            )
        }
        if let sleepType, healthStore.authorizationStatus(for: sleepType) == .sharingAuthorized {
            authorizedMetrics.insert(.sleep)
            let samples = try await sleepSamples(
                type: sleepType, store: healthStore, now: now, calendar: calendar
            )
            let summary = HealthSleep.summarize(samples: samples, now: now, calendar: calendar)
            sleepMinutes = summary.minutes
            sleepAverageMinutes = summary.averageMinutes
            sleepLabel = summary.label
        }

        guard !authorizedMetrics.isEmpty else { throw HealthFetchError.notAuthorized }
        let values = HealthSnapshotValues(
            steps: steps,
            distance: distance,
            sleepMinutes: sleepMinutes,
            sleepAverageMinutes: sleepAverageMinutes,
            sleepLabel: sleepLabel
        )
        guard values.hasAnyMetric else { throw HealthFetchError.noData }
        return values
    }

    /// Today's cumulative total for one quantity type. A nil statistics
    /// result stays nil; it is never coerced to a fake zero.
    private func todayTotal(
        type: HKQuantityType,
        unit: HKUnit,
        store: HKHealthStore,
        now: Date,
        calendar: Calendar
    ) async throws -> Double? {
        // VERIFY: HKQuery.predicateForSamples(withStart:end:options:) with
        // .strictStartDate covers [startOfDay, now] as intended.
        let startOfDay = calendar.startOfDay(for: now)
        let predicate = HKQuery.predicateForSamples(
            withStart: startOfDay, end: now, options: .strictStartDate
        )
        return try await withCheckedThrowingContinuation {
            (continuation: CheckedContinuation<Double?, Error>) in
            // VERIFY: HKStatisticsQuery quantitySamplePredicate initializer and
            // .cumulativeSum option; handler may run on an arbitrary queue.
            let query = HKStatisticsQuery(
                quantityType: type,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum
            ) { _, statistics, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                continuation.resume(returning: statistics?.sumQuantity()?.doubleValue(for: unit))
            }
            store.execute(query)
        }
    }

    private func sleepSamples(
        type: HKCategoryType,
        store: HKHealthStore,
        now: Date,
        calendar: Calendar
    ) async throws -> [HealthSleepSample] {
        let startOfDay = calendar.startOfDay(for: now)
        // Eight days back covers the seven noon-to-noon windows
        // HealthSleep.summarize builds, including a window that started
        // before today.
        let windowStart = calendar.date(byAdding: .day, value: -8, to: startOfDay) ?? startOfDay
        // VERIFY: predicateForSamples strictStartDate start bound, as above.
        let predicate = HKQuery.predicateForSamples(
            withStart: windowStart, end: now, options: .strictStartDate
        )
        // VERIFY: HKSampleSortIdentifierEndDate sort key.
        let sort = [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: true)]
        return try await withCheckedThrowingContinuation {
            (continuation: CheckedContinuation<[HealthSleepSample], Error>) in
            // VERIFY: HKSampleQuery init, HKObjectQueryNoLimit, and delivery of
            // HKCategorySample values for .sleepAnalysis on iOS 17.
            let query = HKSampleQuery(
                sampleType: type,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: sort
            ) { (_: HKSampleQuery, samples: [HKSample]?, error: Error?) in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                let mapped: [HealthSleepSample] = (samples ?? []).compactMap { (element: HKSample) -> HealthSleepSample? in
                    guard let sample = element as? HKCategorySample else { return nil }
                    // Map the sleep-analysis cases to the raw values
                    // HealthSleep.classify expects (0 inBed / 5 awake);
                    // every other case counts as sleep. (The enum's
                    // rawValue is not an Int on this SDK, hence the switch.)
                    let categoryRawValue: Int
                    switch sample.value {
                    case .inBed: categoryRawValue = 0
                    case .awake: categoryRawValue = 5
                    default: categoryRawValue = 1
                    }
                    let isSleep = HealthSleep.classify(categoryRawValue: categoryRawValue)
                    return HealthSleepSample(
                        start: sample.startDate, end: sample.endDate, isSleep: isSleep
                    )
                }
                continuation.resume(returning: mapped)
            }
            store.execute(query)
        }
    }
}

@MainActor
final class HealthFetcher {
    private let store: LocalStore
    private let appGroup: String?
    private let client: HealthKitHealthClient
    private var isRefreshing = false
    private var refreshAgainRequested = false

    init(
        store: LocalStore,
        appGroup: String?,
        client: HealthKitHealthClient = HealthKitHealthClient()
    ) {
        self.store = store
        self.appGroup = appGroup
        self.client = client
    }

    func healthRequests() -> [HealthFetchRequest] {
        let widgets = (try? store.fetchAll(SavedWidget.self)) ?? []
        return widgets.compactMap { widget in
            guard let design = try? JSONDecoder().decode(
                WidgetDesign.self, from: Data(widget.designJSON.utf8)
            ), let binding = design.bindings?.health
            else { return nil }
            let metrics = binding.metrics.compactMap {
                HealthQueryMetric(rawValue: $0.rawValue)
            }
            guard !metrics.isEmpty else { return nil }
            return HealthFetchRequest(widgetID: widget.id, metrics: metrics)
        }
    }

    @discardableResult
    func refreshAll() async -> HealthRefreshReport? {
        if isRefreshing {
            refreshAgainRequested = true
            return nil
        }
        isRefreshing = true
        defer { isRefreshing = false }
        var succeeded: Set<String> = []
        var failed: Set<String> = []
        var anyRun = false
        func accumulate(_ report: HealthRefreshReport?) {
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
        return HealthRefreshReport(
            succeededWidgetIDs: succeeded.sorted(),
            failedWidgetIDs: failed.subtracting(succeeded).sorted()
        )
    }

    private func runRefreshOnce() async -> HealthRefreshReport? {
        guard let snapshotStore = HealthSnapshotStore(appGroup: appGroup) else { return nil }
        let coordinator = HealthFetchCoordinator(
            store: snapshotStore, client: client, source: "healthkit"
        )
        let report = await coordinator.refresh(requests: healthRequests())
        if !report.succeededWidgetIDs.isEmpty {
            WidgetBridge.reload()
        }
        NotificationCenter.default.post(name: .sillHealthDidRefresh, object: nil)
        return report
    }
}

extension WidgetHealthSnapshot {
    /// Display values for one render, or nil when there is nothing honest to
    /// show. Delegates to SharedStore displayValues(at:calendar:): nil when
    /// there are no metrics, no fetch time, or the snapshot is over 48 hours
    /// old; steps and distance are dropped once the fetch day has passed,
    /// while sleep fields are kept.
    ///
    /// Duplicated in Widget/SillWidgets.swift, which cannot import the app
    /// target. Keep the two copies in sync.
    func healthData(at now: Date, calendar: Calendar) -> HealthData? {
        guard let values = displayValues(at: now, calendar: calendar) else { return nil }
        return HealthData(
            steps: values.steps,
            distance: values.distance,
            sleepMinutes: values.sleepMinutes,
            sleepAverageMinutes: values.sleepAverageMinutes,
            sleepLabel: values.sleepLabel
        )
    }
}
