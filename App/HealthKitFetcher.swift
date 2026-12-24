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
// requested. HealthKit hides read authorization (authorizationStatus(for:)
// is the WRITE status), so the fetcher asks only whether the user has
// answered the read prompt for the requested types: if not, it throws
// HealthFetchError.notAuthorized without querying; if answered, it queries
// every requested type. A denied read returns no samples, so its field
// stays nil (never zero), and when nothing came back the fetch throws
// HealthFetchError.noData. The coordinator records either as a failed
// attempt and keeps the prior snapshot. See docs/LESSONS.md.
struct HealthKitHealthClient: HealthClient {
    func fetchHealth(metrics asked: [HealthQueryMetric]) async throws -> HealthSnapshotValues {
        guard HKHealthStore.isHealthDataAvailable() else {
            throw HealthFetchError.unavailable
        }
        guard !asked.isEmpty else { throw HealthFetchError.noData }
        let healthStore = HKHealthStore()
        // One value the person was never asked about must not blank the ones
        // they already allowed, so each metric is checked by itself.
        // VERIFY: async statusForAuthorizationRequest(toShare:read:) (iOS 15+).
        // It never prompts.
        var metrics: [HealthQueryMetric] = []
        for metric in asked {
            guard let type = Self.readType(for: metric),
                  let status = try? await healthStore.statusForAuthorizationRequest(toShare: [], read: [type]),
                  HealthReadGate.mayQuery(status == .unnecessary ? .answered : .notAsked)
            else { continue }
            metrics.append(metric)
        }
        guard !metrics.isEmpty else { throw HealthFetchError.notAuthorized }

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

        let now = Date()
        let calendar = Calendar.current
        var steps: Double?
        var distance: Double?
        var sleepMinutes: Double?
        var sleepAverageMinutes: Double?
        var sleepLabel: String?
        var deepSleepMinutes: Double?
        var remSleepMinutes: Double?
        var coreSleepMinutes: Double?
        var awakeMinutes: Double?
        var heartRate: Double?
        var restingHeartRate: Double?
        var hrv: Double?
        var spo2: Double?
        var respiratoryRate: Double?
        var vo2Max: Double?
        var activeEnergy: Double?
        var basalEnergy: Double?
        var exerciseMinutes: Double?
        var standHours: Double?
        var weight: Double?
        var height: Double?
        var flightsClimbed: Double?
        var walkingSpeed: Double?
        var stepLength: Double?
        var bodyMassIndex: Double?
        var latestWorkoutMinutesAgo: Double?
        var latestWorkoutMinutes: Double?
        var latestWorkoutEnergy: Double?
        var latestWorkoutName: String?
        var waterLiters: Double?
        var mindfulMinutes: Double?
        var moveGoal: Double?
        var exerciseGoal: Double?
        var standGoal: Double?
        var daily: [String: [Double]] = [:]
        var authorizedMetrics: Set<HealthQueryMetric> = []

        // The prompt was answered for every requested type, so each is
        // queried. authorizedMetrics means "requested and answered"; a
        // denied read simply comes back empty.
        if let stepType {
            authorizedMetrics.insert(.steps)
            // One empty reading must not take the others down with it.
            steps = try? await todayTotal(
                type: stepType, unit: HKUnit.count(),
                store: healthStore, now: now, calendar: calendar
            )
        }
        if let distanceType {
            authorizedMetrics.insert(.distance)
            distance = try? await todayTotal(
                type: distanceType, unit: HKUnit.meter(),
                store: healthStore, now: now, calendar: calendar
            )
        }
        if let sleepType {
            authorizedMetrics.insert(.sleep)
            let samples = (try? await sleepSamples(
                type: sleepType, store: healthStore, now: now, calendar: calendar
            )) ?? []
            let summary = HealthSleep.summarize(samples: samples, now: now, calendar: calendar)
            sleepMinutes = summary.minutes
            sleepAverageMinutes = summary.averageMinutes
            sleepLabel = summary.label
            if !summary.nights.isEmpty { daily["sleepMinutes"] = summary.nights }
            let stages = HealthSleep.stages(samples: samples, now: now, calendar: calendar)
            deepSleepMinutes = stages.deepMinutes
            remSleepMinutes = stages.remMinutes
            coreSleepMinutes = stages.coreMinutes
            awakeMinutes = stages.awakeMinutes
        }

        // Latest-sample metrics. Each is queried only when its metric was
        // requested and the type is authorized; a missing type or sample
        // leaves the field nil (never zero). Windows: heart rate is a
        // today value; the slower vitals look back 7 days; weight/height/
        // BMI/VO2 max take the latest sample ever (they change slowly).
        func latest(
            _ metric: HealthQueryMetric,
            _ identifier: HKQuantityTypeIdentifier,
            unit: HKUnit,
            windowDays: Int?
        ) async -> Double? {
            guard metrics.contains(metric),
                  let type = HKQuantityType.quantityType(forIdentifier: identifier)
            else { return nil }
            authorizedMetrics.insert(metric)
            return try? await latestValue(
                type: type, unit: unit, store: healthStore, now: now,
                windowDays: windowDays
            )
        }

        heartRate = await latest(.heartRate, .heartRate, unit: .count().unitDivided(by: .minute()), windowDays: 0)
        restingHeartRate = await latest(.restingHeartRate, .restingHeartRate, unit: .count().unitDivided(by: .minute()), windowDays: nil)
        hrv = await latest(.hrv, .heartRateVariabilitySDNN, unit: .secondUnit(with: .milli), windowDays: 7)
        spo2 = await latest(.spo2, .oxygenSaturation, unit: .percent(), windowDays: 7)
        respiratoryRate = await latest(.respiratoryRate, .respiratoryRate, unit: .count().unitDivided(by: .minute()), windowDays: 7)
        vo2Max = await latest(.vo2Max, .vo2Max, unit: HKUnit(from: "ml/(kg*min)"), windowDays: nil)
        weight = await latest(.weight, .bodyMass, unit: .gramUnit(with: .kilo), windowDays: nil)
        height = await latest(.height, .height, unit: .meter(), windowDays: nil)
        walkingSpeed = await latest(.walkingSpeed, .walkingSpeed, unit: .meter().unitDivided(by: .second()), windowDays: 7)
        stepLength = await latest(.stepLength, .walkingStepLength, unit: .meter(), windowDays: 7)
        bodyMassIndex = await latest(.bodyMassIndex, .bodyMassIndex, unit: .count(), windowDays: nil)

        // Today-total metrics beyond steps/distance ride the same
        // cumulative-statistics path.
        func today(
            _ metric: HealthQueryMetric,
            _ identifier: HKQuantityTypeIdentifier,
            unit: HKUnit
        ) async -> Double? {
            guard metrics.contains(metric),
                  let type = HKQuantityType.quantityType(forIdentifier: identifier)
            else { return nil }
            authorizedMetrics.insert(metric)
            return try? await todayTotal(
                type: type, unit: unit, store: healthStore, now: now, calendar: calendar
            )
        }

        activeEnergy = await today(.activeEnergy, .activeEnergyBurned, unit: .kilocalorie())
        basalEnergy = await today(.basalEnergy, .basalEnergyBurned, unit: .kilocalorie())
        exerciseMinutes = await today(.exerciseMinutes, .appleExerciseTime, unit: .minute())
        standHours = await today(.standHours, .appleStandTime, unit: .minute()).map { $0 / 60 }
        flightsClimbed = await today(.flightsClimbed, .flightsClimbed, unit: .count())
        // VERIFY: .dietaryWater with HKUnit.liter() on iOS 17.
        waterLiters = await today(.water, .dietaryWater, unit: .liter())

        // Mindful minutes: sum of today's mindful session durations.
        // VERIFY: HKSampleQuery delivery of .mindfulSession category
        // samples on iOS 17.
        if metrics.contains(.mindful),
           let mindfulType = HKCategoryType.categoryType(forIdentifier: .mindfulSession) {
            authorizedMetrics.insert(.mindful)
            mindfulMinutes = try? await todayDurationMinutes(
                type: mindfulType, store: healthStore, now: now, calendar: calendar
            )
        }

        // Activity ring goals from today's HKActivitySummary. The ring
        // values themselves are activeEnergy, exerciseMinutes, standHours.
        if metrics.contains(.rings) {
            authorizedMetrics.insert(.rings)
            if let goals = try? await todayActivityGoals(store: healthStore, now: now, calendar: calendar) {
                moveGoal = goals.move
                exerciseGoal = goals.exercise
                standGoal = goals.stand
            }
        }

        // Latest workout, and how many there were on each of 14 days.
        if metrics.contains(.workouts) {
            authorizedMetrics.insert(.workouts)
            if let last = try? await workouts(since: nil, limit: 1, store: healthStore).first {
                latestWorkoutMinutesAgo = max(0, now.timeIntervalSince(last.endDate) / 60)
                latestWorkoutMinutes = last.duration / 60
                latestWorkoutEnergy = last.statistics(for: HKQuantityType(.activeEnergyBurned))?
                    .sumQuantity()?.doubleValue(for: .kilocalorie())
                latestWorkoutName = Self.workoutName(last.workoutActivityType)
            }
            let midnight = calendar.startOfDay(for: now)
            if latestWorkoutMinutesAgo != nil,
               let start = calendar.date(byAdding: .day, value: -13, to: midnight),
               let recent = try? await workouts(since: start, limit: HKObjectQueryNoLimit, store: healthStore) {
                daily["workouts"] = (0..<14).map { offset in
                    guard let day = calendar.date(byAdding: .day, value: offset, to: start) else { return 0 }
                    return Double(recent.filter { calendar.isDate($0.startDate, inSameDayAs: day) }.count)
                }
            }
        }

        // Two weeks of daily totals, for "this week" and "compared with last
        // week". Sleep reuses the seven nights read above.
        for (field, type, unit) in [
            ("steps", stepType, HKUnit.count()),
            ("distance", distanceType, HKUnit.meter()),
            ("activeEnergy", metrics.contains(.activeEnergy)
                ? HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned) : nil, HKUnit.kilocalorie()),
            ("exerciseMinutes", metrics.contains(.exerciseMinutes)
                ? HKQuantityType.quantityType(forIdentifier: .appleExerciseTime) : nil, HKUnit.minute()),
        ] {
            guard let type,
                  let days = try? await dailyTotals(
                      type: type, unit: unit, days: 14,
                      store: healthStore, now: now, calendar: calendar
                  ), days.contains(where: { $0 > 0 })
            else { continue }
            daily[field] = days
        }

        // Readings are averaged per day, and a day without one is left out:
        // a zero would draw a heart that stopped.
        for (field, metric, identifier, unit) in [
            ("restingHeartRate", HealthQueryMetric.restingHeartRate,
             HKQuantityTypeIdentifier.restingHeartRate, HKUnit.count().unitDivided(by: .minute())),
            ("hrv", HealthQueryMetric.hrv,
             HKQuantityTypeIdentifier.heartRateVariabilitySDNN, HKUnit.secondUnit(with: .milli)),
        ] where metrics.contains(metric) {
            guard let type = HKQuantityType.quantityType(forIdentifier: identifier),
                  let days = try? await dailyTotals(
                      type: type, unit: unit, days: 7, average: true,
                      store: healthStore, now: now, calendar: calendar
                  ).filter({ $0 > 0 }), days.count > 1
            else { continue }
            daily[field] = days
        }

        guard !authorizedMetrics.isEmpty else { throw HealthFetchError.notAuthorized }
        let values = HealthSnapshotValues(
            steps: steps,
            distance: distance,
            sleepMinutes: sleepMinutes,
            sleepAverageMinutes: sleepAverageMinutes,
            sleepLabel: sleepLabel,
            heartRate: heartRate,
            restingHeartRate: restingHeartRate,
            hrv: hrv,
            spo2: spo2,
            respiratoryRate: respiratoryRate,
            vo2Max: vo2Max,
            activeEnergy: activeEnergy,
            basalEnergy: basalEnergy,
            exerciseMinutes: exerciseMinutes,
            standHours: standHours,
            weight: weight,
            height: height,
            flightsClimbed: flightsClimbed,
            walkingSpeed: walkingSpeed,
            stepLength: stepLength,
            bodyMassIndex: bodyMassIndex,
            latestWorkoutMinutesAgo: latestWorkoutMinutesAgo,
            deepSleepMinutes: deepSleepMinutes,
            remSleepMinutes: remSleepMinutes,
            coreSleepMinutes: coreSleepMinutes,
            awakeMinutes: awakeMinutes,
            waterLiters: waterLiters,
            mindfulMinutes: mindfulMinutes,
            moveGoal: moveGoal,
            exerciseGoal: exerciseGoal,
            standGoal: standGoal,
            latestWorkoutMinutes: latestWorkoutMinutes,
            latestWorkoutEnergy: latestWorkoutEnergy,
            latestWorkoutName: latestWorkoutName,
            daily: daily.isEmpty ? nil : daily
        )
        guard values.hasAnyMetric else { throw HealthFetchError.noData }
        return values
    }

    /// The HealthKit read type behind each metric, used for the request
    /// status check. Mirrors UXKit's primer type list; keep the two in sync.
    private static func readType(for metric: HealthQueryMetric) -> HKObjectType? {
        switch metric {
        case .steps: return HKQuantityType.quantityType(forIdentifier: .stepCount)
        case .distance: return HKQuantityType.quantityType(forIdentifier: .distanceWalkingRunning)
        case .sleep: return HKCategoryType.categoryType(forIdentifier: .sleepAnalysis)
        case .heartRate: return HKQuantityType.quantityType(forIdentifier: .heartRate)
        case .restingHeartRate: return HKQuantityType.quantityType(forIdentifier: .restingHeartRate)
        case .hrv: return HKQuantityType.quantityType(forIdentifier: .heartRateVariabilitySDNN)
        case .spo2: return HKQuantityType.quantityType(forIdentifier: .oxygenSaturation)
        case .respiratoryRate: return HKQuantityType.quantityType(forIdentifier: .respiratoryRate)
        case .vo2Max: return HKQuantityType.quantityType(forIdentifier: .vo2Max)
        case .activeEnergy: return HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned)
        case .basalEnergy: return HKQuantityType.quantityType(forIdentifier: .basalEnergyBurned)
        case .exerciseMinutes: return HKQuantityType.quantityType(forIdentifier: .appleExerciseTime)
        case .standHours: return HKQuantityType.quantityType(forIdentifier: .appleStandTime)
        case .weight: return HKQuantityType.quantityType(forIdentifier: .bodyMass)
        case .height: return HKQuantityType.quantityType(forIdentifier: .height)
        case .flightsClimbed: return HKQuantityType.quantityType(forIdentifier: .flightsClimbed)
        case .walkingSpeed: return HKQuantityType.quantityType(forIdentifier: .walkingSpeed)
        case .stepLength: return HKQuantityType.quantityType(forIdentifier: .walkingStepLength)
        case .bodyMassIndex: return HKQuantityType.quantityType(forIdentifier: .bodyMassIndex)
        case .workouts: return HKWorkoutType.workoutType()
        case .water: return HKQuantityType.quantityType(forIdentifier: .dietaryWater)
        case .mindful: return HKCategoryType.categoryType(forIdentifier: .mindfulSession)
        case .rings: return HKObjectType.activitySummaryType()
        }
    }

    /// The most recent sample value for a quantity type in the window.
    /// `windowDays` 0 means today only, nil means no lower bound. A nil
    /// result stays nil; it is never coerced to a fake zero.
    // VERIFY: HKSampleQuery with end-date sort, limit 1, on iOS 17.
    private func latestValue(
        type: HKQuantityType,
        unit: HKUnit,
        store: HKHealthStore,
        now: Date,
        windowDays: Int?
    ) async throws -> Double? {
        let start: Date
        if let windowDays {
            let calendar = Calendar.current
            start = calendar.date(byAdding: .day, value: -windowDays, to: calendar.startOfDay(for: now)) ?? now
        } else {
            start = .distantPast
        }
        let predicate = HKQuery.predicateForSamples(
            withStart: start, end: now, options: .strictStartDate
        )
        let sort = [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)]
        return try await withCheckedThrowingContinuation {
            (continuation: CheckedContinuation<Double?, Error>) in
            let query = HKSampleQuery(
                sampleType: type,
                predicate: predicate,
                limit: 1,
                sortDescriptors: sort
            ) { (_: HKSampleQuery, samples: [HKSample]?, error: Error?) in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                let value = (samples?.first as? HKQuantitySample)?.quantity.doubleValue(for: unit)
                continuation.resume(returning: value)
            }
            store.execute(query)
        }
    }

    /// Workouts that started after `since`, newest first.
    // VERIFY: HKSampleQuery over HKWorkoutType, and workout statistics(for:), on iOS 17.
    private func workouts(since: Date?, limit: Int, store: HKHealthStore) async throws -> [HKWorkout] {
        let sort = [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)]
        let predicate = since.map { HKQuery.predicateForSamples(withStart: $0, end: nil, options: .strictStartDate) }
        return try await withCheckedThrowingContinuation {
            (continuation: CheckedContinuation<[HKWorkout], Error>) in
            let query = HKSampleQuery(
                sampleType: HKWorkoutType.workoutType(),
                predicate: predicate,
                limit: limit,
                sortDescriptors: sort
            ) { (_: HKSampleQuery, samples: [HKSample]?, error: Error?) in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                continuation.resume(returning: (samples ?? []).compactMap { $0 as? HKWorkout })
            }
            store.execute(query)
        }
    }

    /// The common kinds by name. Anything else is a "Workout".
    private static func workoutName(_ type: HKWorkoutActivityType) -> String {
        switch type {
        case .running: return "Run"
        case .walking: return "Walk"
        case .cycling: return "Ride"
        case .hiking: return "Hike"
        case .swimming: return "Swim"
        case .yoga: return "Yoga"
        case .pilates: return "Pilates"
        case .rowing: return "Rowing"
        case .basketball: return "Basketball"
        case .soccer: return "Football"
        case .tennis: return "Tennis"
        case .badminton: return "Badminton"
        case .volleyball: return "Volleyball"
        case .boxing: return "Boxing"
        case .traditionalStrengthTraining, .functionalStrengthTraining: return "Strength"
        case .coreTraining: return "Core"
        case .highIntensityIntervalTraining: return "HIIT"
        case .elliptical: return "Elliptical"
        case .stairClimbing: return "Stairs"
        default: return "Workout"
        }
    }

    /// Today's total minutes across category samples (mindful sessions),
    /// clipped to [startOfDay, now]. Nil when there are no samples, never
    /// a fake zero.
    private func todayDurationMinutes(
        type: HKCategoryType,
        store: HKHealthStore,
        now: Date,
        calendar: Calendar
    ) async throws -> Double? {
        let startOfDay = calendar.startOfDay(for: now)
        let predicate = HKQuery.predicateForSamples(
            withStart: startOfDay, end: now, options: []
        )
        return try await withCheckedThrowingContinuation {
            (continuation: CheckedContinuation<Double?, Error>) in
            let query = HKSampleQuery(
                sampleType: type,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: nil
            ) { (_: HKSampleQuery, samples: [HKSample]?, error: Error?) in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                let samples = samples ?? []
                guard !samples.isEmpty else {
                    continuation.resume(returning: nil)
                    return
                }
                let seconds = samples.reduce(0.0) { total, sample in
                    let start = max(sample.startDate, startOfDay)
                    let end = min(sample.endDate, now)
                    return total + max(0, end.timeIntervalSince(start))
                }
                continuation.resume(returning: seconds / 60)
            }
            store.execute(query)
        }
    }

    /// Today's Activity ring goals: move (kcal), exercise (minutes), stand
    /// (hours). Throws when there is no summary for today.
    // VERIFY: HKActivitySummaryQuery(predicate:resultsHandler:),
    // HKQuery.predicate(forActivitySummariesBetweenStart:end:),
    // activeEnergyBurnedGoal, and the optional exerciseTimeGoal and
    // standHoursGoal (iOS 16+, replacing the deprecated appleExerciseTimeGoal
    // and appleStandHoursGoal) on iOS 17.
    private func todayActivityGoals(
        store: HKHealthStore,
        now: Date,
        calendar: Calendar
    ) async throws -> (move: Double?, exercise: Double?, stand: Double?) {
        var components = calendar.dateComponents([.era, .year, .month, .day], from: now)
        components.calendar = calendar
        let predicate = HKQuery.predicate(
            forActivitySummariesBetweenStart: components, end: components
        )
        return try await withCheckedThrowingContinuation {
            (continuation: CheckedContinuation<(move: Double?, exercise: Double?, stand: Double?), Error>) in
            let query = HKActivitySummaryQuery(predicate: predicate) { _, summaries, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let summary = summaries?.first else {
                    continuation.resume(throwing: HealthFetchError.noData)
                    return
                }
                let move = summary.activeEnergyBurnedGoal.doubleValue(for: .kilocalorie())
                let exercise = summary.exerciseTimeGoal?.doubleValue(for: .minute())
                let stand = summary.standHoursGoal?.doubleValue(for: .count())
                // A zero goal means the ring has no goal set; keep it nil.
                continuation.resume(returning: (
                    move: move > 0 ? move : nil,
                    exercise: (exercise ?? 0) > 0 ? exercise : nil,
                    stand: (stand ?? 0) > 0 ? stand : nil
                ))
            }
            store.execute(query)
        }
    }

    /// Today's cumulative total for one quantity type. Nothing recorded
    /// today is a true zero only when the past week has samples, because a
    /// refused read also comes back empty. Otherwise it stays nil.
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
        let total: Double? = try await withCheckedThrowingContinuation {
            (continuation: CheckedContinuation<Double?, Error>) in
            // VERIFY: HKStatisticsQuery quantitySamplePredicate initializer and
            // .cumulativeSum option; handler may run on an arbitrary queue.
            let query = HKStatisticsQuery(
                quantityType: type,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum
            ) { _, statistics, error in
                // HealthKit reports "no samples yet today" as an error.
                if let error, (error as? HKError)?.code != .errorNoData {
                    continuation.resume(throwing: error)
                    return
                }
                continuation.resume(returning: statistics?.sumQuantity()?.doubleValue(for: unit))
            }
            store.execute(query)
        }
        if let total { return total }
        let recent = try? await latestValue(
            type: type, unit: unit, store: store, now: now, windowDays: 7
        )
        return recent == nil ? nil : 0
    }

    /// One total per calendar day, oldest first, today last. A day without
    /// samples counts as 0 here, because the chart needs its place.
    // VERIFY: HKStatisticsCollectionQuery with a daily interval on iOS 17.
    private func dailyTotals(
        type: HKQuantityType,
        unit: HKUnit,
        days: Int,
        average: Bool = false,
        store: HKHealthStore,
        now: Date,
        calendar: Calendar
    ) async throws -> [Double] {
        let today = calendar.startOfDay(for: now)
        guard let start = calendar.date(byAdding: .day, value: 1 - days, to: today) else { return [] }
        let predicate = HKQuery.predicateForSamples(
            withStart: start, end: now, options: .strictStartDate
        )
        return try await withCheckedThrowingContinuation {
            (continuation: CheckedContinuation<[Double], Error>) in
            let query = HKStatisticsCollectionQuery(
                quantityType: type,
                quantitySamplePredicate: predicate,
                options: average ? .discreteAverage : .cumulativeSum,
                anchorDate: today,
                intervalComponents: DateComponents(day: 1)
            )
            query.initialResultsHandler = { _, results, error in
                if let error, (error as? HKError)?.code != .errorNoData {
                    continuation.resume(throwing: error)
                    return
                }
                continuation.resume(returning: (0..<days).map { offset in
                    guard let day = calendar.date(byAdding: .day, value: offset, to: start) else { return 0 }
                    let found = results?.statistics(for: day)
                    return (average ? found?.averageQuantity() : found?.sumQuantity())?.doubleValue(for: unit) ?? 0
                })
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
                    // HKCategorySample.value is the raw
                    // HKCategoryValueSleepAnalysis integer (0 inBed /
                    // 5 awake, see HealthSleep.classify).
                    let isSleep = HealthSleep.classify(categoryRawValue: sample.value)
                    return HealthSleepSample(
                        start: sample.startDate, end: sample.endDate, isSleep: isSleep,
                        stageRawValue: sample.value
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
            sleepLabel: values.sleepLabel,
            heartRate: values.heartRate,
            restingHeartRate: values.restingHeartRate,
            hrv: values.hrv,
            spo2: values.spo2,
            respiratoryRate: values.respiratoryRate,
            vo2Max: values.vo2Max,
            activeEnergy: values.activeEnergy,
            basalEnergy: values.basalEnergy,
            exerciseMinutes: values.exerciseMinutes,
            standHours: values.standHours,
            weight: values.weight,
            height: values.height,
            flightsClimbed: values.flightsClimbed,
            walkingSpeed: values.walkingSpeed,
            stepLength: values.stepLength,
            bodyMassIndex: values.bodyMassIndex,
            latestWorkoutMinutesAgo: values.latestWorkoutMinutesAgo,
            deepSleepMinutes: values.deepSleepMinutes,
            remSleepMinutes: values.remSleepMinutes,
            coreSleepMinutes: values.coreSleepMinutes,
            awakeMinutes: values.awakeMinutes,
            waterLiters: values.waterLiters,
            mindfulMinutes: values.mindfulMinutes,
            moveGoal: values.moveGoal,
            exerciseGoal: values.exerciseGoal,
            standGoal: values.standGoal,
            latestWorkoutMinutes: values.latestWorkoutMinutes,
            latestWorkoutEnergy: values.latestWorkoutEnergy,
            latestWorkoutName: values.latestWorkoutName,
            daily: values.daily
        )
    }
}
