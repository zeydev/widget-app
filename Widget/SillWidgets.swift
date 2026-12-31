import AppIntents
import SharedStore
import SwiftUI
import UIKit
import WidgetCore
import WidgetKit

/// One timeline entry. Only the entry date and a small content value are kept,
/// so a minute-by-minute timeline stays cheap.
struct DesignEntry: TimelineEntry {
    enum Content {
        case design(WidgetDesign)
        case noSelection
        case removed
        /// Access ended. Carries only the name, so nothing of the design can
        /// reach the Home Screen.
        case paused(name: String)
    }

    let date: Date
    let content: Content
    /// Nil for "choose a design" and for the gallery placeholder.
    let designID: String?
    /// The gallery snapshot rendered by the app at save time. Used only by
    /// `placeholder(in:)`, never as the live view.
    let placeholderPreviewID: String?
    /// Latest weather snapshot values for the design, when one exists.
    var weather: WeatherSnapshotValues? = nil
    /// Latest health snapshot for the design, when one exists. Carried only
    /// on `.design` entries, like weather.
    var health: WidgetHealthSnapshot? = nil
    /// Latest web snapshot for the design, when one exists. Carried only
    /// on `.design` entries, like weather.
    var web: WidgetWebSnapshot? = nil
    /// Latest calendar snapshot for the design, when one exists.
    var calendar: WidgetCalendarSnapshot? = nil
    /// Latest location snapshot for the design, when one exists.
    var location: WidgetLocationSnapshot? = nil
    /// Latest contacts snapshot for the design, when one exists.
    var contacts: WidgetContactsSnapshot? = nil
    /// Latest photo snapshot for the design, when one exists.
    var photo: WidgetPhotoSnapshot? = nil
    /// Latest motion snapshot for the design, when one exists.
    var motion: WidgetMotionSnapshot? = nil
    /// Latest Focus snapshot for the design, when one exists.
    var focus: WidgetFocusSnapshot? = nil
    /// Latest music snapshot for the design, when one exists.
    var music: WidgetMusicSnapshot? = nil
    /// Device-global Apple Home snapshot from the last app open, when one
    /// exists. HomeKit cannot be read here, so values can be stale.
    var home: WidgetHomeSnapshot? = nil
    /// Latest feed data for the design, when one exists.
    var feed: WidgetFeedData? = nil
    /// Latest button interaction state for the design, when one exists.
    var state: WidgetInteractionState? = nil

    static func paused(_ summary: PublishedDesignSummary, at date: Date) -> DesignEntry {
        DesignEntry(
            date: date,
            content: .paused(name: summary.name),
            designID: summary.id,
            placeholderPreviewID: nil
        )
    }
}

/// Reads the chosen design from the App Group and plans the timeline with the
/// language's refresh model. It never touches the app database or the network.
struct DesignTimelineProvider<Intent: WidgetConfigurationIntent & DesignSelecting>: AppIntentTimelineProvider {
    typealias Entry = DesignEntry

    let size: WidgetSize
    var accessory: LockScreenFamily? = nil

    private func supports(_ design: WidgetDesign) -> Bool {
        if let accessory { return design.supports(accessory) }
        return design.layout(for: size) != nil
    }

    private var store: DesignStore? {
        DesignStore(appGroup: Bundle.main.appGroupID)
    }

    func placeholder(in context: Context) -> DesignEntry {
        // The gallery shows the first design that fits this family. This reads a
        // small file instead of decoding every design, and only ever for the
        // placeholder. `// ponytail:`
        let first = accessory != nil || WidgetPause.hidesDesign
            ? nil
            : store?.readIndex()?.designs.first { $0.sizes.contains(size.rawValue) }
        return DesignEntry(
            date: .now,
            content: .noSelection,
            designID: nil,
            placeholderPreviewID: first?.id
        )
    }

    // VERIFY: AppIntentTimelineProvider resolves Context to
    // AppIntentTimelineProviderContext and requires these async signatures.
    func snapshot(for configuration: Intent, in context: Context) async -> DesignEntry {
        if let summary = chosenSummary(for: configuration), await WidgetPause.current().isPaused {
            return .paused(summary, at: .now)
        }
        return entry(for: configuration, at: .now)
    }

    func timeline(for configuration: Intent, in context: Context) async -> Timeline<DesignEntry> {
        let now = Date.now
        guard let designJSON = designJSON(for: configuration),
              let design = try? JSONDecoder().decode(WidgetDesign.self, from: designJSON),
              supports(design)
        else {
            // No choice, deleted design, or an unreadable file. Re-check soon so a
            // new publish heals without waiting an hour.
            let retry = now.addingTimeInterval(15 * 60)
            return Timeline(entries: [entry(for: configuration, at: now)], policy: .after(retry))
        }

        let summary = chosenSummary(for: configuration)
        let pause = await WidgetPause.current(now: now)
        if case let .paused(checkAgainAt) = pause {
            // Before LiveRefresh, so a paused widget fetches nothing. A design
            // deleted during the check shows as removed, never as the design.
            let entry = summary.map { DesignEntry.paused($0, at: now) } ?? DesignEntry(
                date: now,
                content: .removed,
                designID: configuration.designID,
                placeholderPreviewID: nil
            )
            return Timeline(entries: [entry], policy: .after(checkAgainAt))
        }

        var nextLive: Date?
        if let id = configuration.designID { nextLive = await LiveRefresh.run(design, id: id, now: now) }

        let dates = DesignTimeline.entries(designJSON: designJSON, now: now)
        let weather = weatherValues(designID: configuration.designID)
        let health = healthSnapshot(designID: configuration.designID)
        let web = webSnapshot(designID: configuration.designID)
        let calendar = calendarValues(designID: configuration.designID)
        let location = locationSnapshot(designID: configuration.designID)
        let contacts = contactsSnapshot(designID: configuration.designID)
        let photo = photoSnapshot(designID: configuration.designID)
        let motion = motionSnapshot(designID: configuration.designID)
        let focus = focusSnapshot(designID: configuration.designID)
        let music = musicSnapshot(designID: configuration.designID)
        let home = homeSnapshot()
        let feed = feedData(designID: configuration.designID)
        let state = stateValues(designID: configuration.designID)
        func made(at date: Date) -> DesignEntry {
            DesignEntry(
                date: date,
                content: .design(design),
                designID: configuration.designID,
                placeholderPreviewID: nil,
                weather: weather,
                health: health,
                web: web,
                calendar: calendar,
                location: location,
                contacts: contacts,
                photo: photo,
                motion: motion,
                focus: focus,
                music: music,
                home: home,
                feed: feed,
                state: state
            )
        }
        // A drawn widget is stored as whole pictures, so only moments that change it are kept.
        // The Lock Screen shows the ordinary layout's facts instead.
        let every = dates.map(\.date)
        let moments: (dates: [Date], askAgain: Date?) = accessory != nil ? (every, nil) : PenTimeline.moments(
            of: design, size: size, dates: every, designID: configuration.designID
        ) { made(at: $0).context(for: design) }
        let entries = moments.dates.map(made(at:))
        let reload = DesignTimeline.reloadDate(designJSON: designJSON, now: now)
        let next = [reload, moments.askAgain, nextLive, pause.checkAgainAt].compactMap { $0 }.min() ?? reload
        return Timeline(entries: entries, policy: .after(next))
    }

    /// Nil when there is no choice or the chosen design is gone.
    private func chosenSummary(for configuration: Intent) -> PublishedDesignSummary? {
        configuration.designID.flatMap { store?.readIndex()?.summary(id: $0) }
    }

    /// Nil when there is no choice or the chosen design is gone.
    private func designJSON(for configuration: Intent) -> Data? {
        guard let store, let designID = configuration.designID else { return nil }
        guard let index = store.readIndex(), index.summary(id: designID) != nil else {
            return nil
        }
        return store.readDesign(id: designID)
    }

    private func entry(for configuration: Intent, at date: Date) -> DesignEntry {
        let weather = weatherValues(designID: configuration.designID)
        let health = healthSnapshot(designID: configuration.designID)
        let web = webSnapshot(designID: configuration.designID)
        let calendar = calendarValues(designID: configuration.designID)
        let location = locationSnapshot(designID: configuration.designID)
        let contacts = contactsSnapshot(designID: configuration.designID)
        let photo = photoSnapshot(designID: configuration.designID)
        let motion = motionSnapshot(designID: configuration.designID)
        let focus = focusSnapshot(designID: configuration.designID)
        let music = musicSnapshot(designID: configuration.designID)
        let home = homeSnapshot()
        let feed = feedData(designID: configuration.designID)
        let state = stateValues(designID: configuration.designID)
        let noSelectionEntry = DesignEntry(
            date: date,
            content: .noSelection,
            designID: configuration.designID,
            placeholderPreviewID: nil
        )
        guard let store, let designID = configuration.designID else { return noSelectionEntry }
        guard let index = store.readIndex(), index.summary(id: designID) != nil else {
            return DesignEntry(
                date: date,
                content: .removed,
                designID: designID,
                placeholderPreviewID: nil
            )
        }
        guard let data = store.readDesign(id: designID),
              let design = try? JSONDecoder().decode(WidgetDesign.self, from: data),
              supports(design)
        else { return noSelectionEntry }
        return DesignEntry(
            date: date,
            content: .design(design),
            designID: designID,
            placeholderPreviewID: nil,
            weather: weather,
            health: health,
            web: web,
            calendar: calendar,
            location: location,
            contacts: contacts,
            photo: photo,
            motion: motion,
            focus: focus,
            music: music,
            home: home,
            feed: feed,
            state: state
        )
    }

    private func weatherValues(designID: String?) -> WeatherSnapshotValues? {
        guard let designID else { return nil }
        return WeatherSnapshotStore(appGroup: Bundle.main.appGroupID)?.read(id: designID)?.values
    }

    private func healthSnapshot(designID: String?) -> WidgetHealthSnapshot? {
        guard let designID else { return nil }
        return HealthSnapshotStore(appGroup: Bundle.main.appGroupID)?.read(id: designID)
    }

    private func webSnapshot(designID: String?) -> WidgetWebSnapshot? {
        guard let designID else { return nil }
        return WebSnapshotStore(appGroup: Bundle.main.appGroupID)?.read(id: designID)
    }
    private func calendarValues(designID: String?) -> WidgetCalendarSnapshot? {
        guard let designID else { return nil }
        return CalendarSnapshotStore(appGroup: Bundle.main.appGroupID)?.read(id: designID)
    }

    private func locationSnapshot(designID: String?) -> WidgetLocationSnapshot? {
        guard let designID else { return nil }
        return LocationSnapshotStore(appGroup: Bundle.main.appGroupID)?.read(id: designID)
    }

    private func contactsSnapshot(designID: String?) -> WidgetContactsSnapshot? {
        guard let designID else { return nil }
        return ContactsSnapshotStore(appGroup: Bundle.main.appGroupID)?.read(id: designID)
    }

    private func photoSnapshot(designID: String?) -> WidgetPhotoSnapshot? {
        guard let designID else { return nil }
        return PhotoSnapshotStore(appGroup: Bundle.main.appGroupID)?.read(id: designID)
    }

    private func motionSnapshot(designID: String?) -> WidgetMotionSnapshot? {
        guard let designID else { return nil }
        return MotionSnapshotStore(appGroup: Bundle.main.appGroupID)?.read(id: designID)
    }

    private func focusSnapshot(designID: String?) -> WidgetFocusSnapshot? {
        guard let designID else { return nil }
        return FocusSnapshotStore(appGroup: Bundle.main.appGroupID)?.read(id: designID)
    }

    private func musicSnapshot(designID: String?) -> WidgetMusicSnapshot? {
        guard let designID else { return nil }
        return MusicSnapshotStore(appGroup: Bundle.main.appGroupID)?.read(id: designID)
    }

    private func homeSnapshot() -> WidgetHomeSnapshot? {
        HomeSnapshotStore(appGroup: Bundle.main.appGroupID)?.read()
    }

    private func feedData(designID: String?) -> WidgetFeedData? {
        guard let designID else { return nil }
        return FeedStore(appGroup: Bundle.main.appGroupID)?.read(id: designID)
    }

    private func stateValues(designID: String?) -> WidgetInteractionState? {
        guard let designID else { return nil }
        return WidgetStateStore(appGroup: Bundle.main.appGroupID)?.read(id: designID)
    }

}

// One host widget per family. Each kind is stable because a placed widget
// remembers it; renaming one orphans that widget.

struct SillSmallWidget: Widget {
    private let kind = "SillSmallWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: SelectSmallDesignIntent.self,
            provider: DesignTimelineProvider<SelectSmallDesignIntent>(size: .small)
        ) { entry in
            SillWidgetView(entry: entry, size: .small)
        }
        .configurationDisplayName("Sill, small")
        .description("Shows the design you pick. Your newest one comes first.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
    }
}

struct SillMediumWidget: Widget {
    private let kind = "SillMediumWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: SelectMediumDesignIntent.self,
            provider: DesignTimelineProvider<SelectMediumDesignIntent>(size: .medium)
        ) { entry in
            SillWidgetView(entry: entry, size: .medium)
        }
        .configurationDisplayName("Sill, medium")
        .description("Shows the design you pick. Your newest one comes first.")
        .supportedFamilies([.systemMedium])
        .contentMarginsDisabled()
    }
}

struct SillLargeWidget: Widget {
    private let kind = "SillLargeWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: SelectLargeDesignIntent.self,
            provider: DesignTimelineProvider<SelectLargeDesignIntent>(size: .large)
        ) { entry in
            SillWidgetView(entry: entry, size: .large)
        }
        .configurationDisplayName("Sill, large")
        .description("Shows the design you pick. Your newest one comes first.")
        .supportedFamilies([.systemLarge])
        .contentMarginsDisabled()
    }
}

extension DesignEntry {
    /// Everything the design can read at this entry's moment.
    ///
    /// Health is judged at the entry's date, so a timeline entry that crosses
    /// midnight drops intraday steps and distance for that entry instead of
    /// showing the fetch day's numbers as today's.
    func context(for design: WidgetDesign) -> WidgetContext {
        WidgetContext.make(
            design: design,
            now: date,
            timeZone: .current,
            // Never the built-in example, which would look real.
            weather: weather?.weatherData ?? WeatherData.missing,
            health: health?.healthData(at: date, calendar: Calendar.current),
            web: web?.values?.widgetCoreFields,
            calendarData: calendar?.contextData,
            location: location?.locationData(at: date),
            contactsData: contacts?.contextData,
            photosData: photo?.contextData,
            motionData: motion?.contextData,
            focusData: focus?.contextData,
            musicData: music?.contextData,
            homeData: home?.contextData,
            feedData: feed.map { $0.widgetCoreFields(mappings: design.bindings?.feed?.mappings ?? [:]) },
            battery: BatteryStore.stored(appGroup: Bundle.main.appGroupID).map {
                BatteryData(level: $0.level, isCharging: $0.isCharging, state: $0.state)
            },
            state: state
        )
    }
}

// The family is new in the iOS 27 SDK, so Xcode 26 builds leave it out.
// WidgetSize.isAvailable uses the same check.
#if compiler(>=6.4)
@available(iOS 27.0, *)
struct SillExtraLargeWidget: Widget {
    private let kind = "SillExtraLargeWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: SelectExtraLargeDesignIntent.self,
            provider: DesignTimelineProvider<SelectExtraLargeDesignIntent>(size: .extraLarge)
        ) { entry in
            SillWidgetView(entry: entry, size: .extraLarge)
        }
        .configurationDisplayName("Sill, extra large")
        .description("Shows the design you pick. Your newest one comes first.")
        .supportedFamilies([.systemExtraLargePortrait])
        .contentMarginsDisabled()
    }
}
#endif

struct SillWidgetView: View {
    let entry: DesignEntry
    let size: WidgetSize
    var accessory: LockScreenFamily? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.widgetRenderingMode) private var renderingMode

    /// In full colour the design paints its own ground over the container.
    /// iOS lays a grey sheen on a dark container, so dark blue came out grey,
    /// and StandBy takes the container away. Only a tinted Home Screen is left
    /// to the container, which it removes to keep the words readable.
    private var contentDrawsBackdrop: Bool { renderingMode == .fullColor }

    /// Nil for placeholder states, so those taps just open the app.
    private var widgetURL: URL? {
        guard let designID = entry.designID else { return nil }
        if case .paused = entry.content { return URL(string: "sill://paused/\(designID)") }
        return URL(string: "sill://widget/\(designID)")
    }

    private var accessibilityChildren: AccessibilityChildBehavior {
        if case let .design(design) = entry.content, design.containsButton { return .contain }
        return .combine
    }

    var body: some View {
        content
            // Tapping a placed widget opens its detail screen. The scheme
            // literal must match APP_URL_SCHEME in the app target.
            .widgetURL(widgetURL)
            .accessibilityElement(children: accessibilityChildren)
            // The design's ground and picture are the container, so a tinted
            // Home Screen can remove them. Drawn as content they would turn
            // into one solid block. Placeholder states get the system
            // background they were designed against.
            .containerBackground(for: .widget) {
                if accessory != nil {
                    Color.clear
                } else {
                    homeBackground
                }
            }
    }

    @ViewBuilder private var homeBackground: some View {
        switch entry.content {
        case let .design(design): WidgetBackdrop(design: featured(design), size: size, colorScheme: colorScheme)
        case .paused: PausedWidgetCard.background(colorScheme)
        case .noSelection, .removed: Color(.systemBackground)
        }
    }

    @ViewBuilder private var content: some View {
        if let id = entry.placeholderPreviewID, let image = previewImage(id: id) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .clipped()
        } else {
            switch entry.content {
            case let .design(design):
                let shown = featured(design)
                let widget = WidgetView(
                    design: shown,
                    size: size,
                    context: entry.context(for: shown),
                    colorScheme: colorScheme,
                    imageResolver: { resolvedImage(id: $0) },
                    designID: entry.designID
                )
                if let accessory {
                    widget.lockScreen(accessory)
                } else {
                    widget.drawingBackdrop(contentDrawsBackdrop)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            case .noSelection:
                message("Choose a design in Edit Widget", systemImage: "square.grid.2x2")
            case .removed:
                message("This widget was removed", systemImage: "trash")
            case let .paused(name):
                if accessory != nil {
                    message("Paused", systemImage: "lock.fill")
                } else {
                    PausedWidgetCard(name: name, size: size)
                }
            }
        }
    }

    private func featured(_ design: WidgetDesign) -> WidgetDesign {
        (entry.photo?.values).flatMap { $0.assetID.isEmpty ? nil : design.featuringPhotoData(assetID: $0.assetID) } ?? design
    }

    // WidgetKit drops a widget whose images hold too many pixels, and the
    // stored photos go up to 1600 px, so the Home Screen gets a smaller copy.
    // Extra Large shows a photo at more than twice the height, so it gets more.
    // ponytail: made on every render; store a widget-size file if it is slow.
    private func resolvedImage(id: String) -> Image? {
        guard let store = AssetStore(appGroup: Bundle.main.appGroupID),
              let data = PhotoEncoding.downsampledJPEG(fromURL: store.assetURL(id: id), maxSide: size == .extraLarge ? 1200 : 800),
              let image = UIImage(data: data)
        else { return nil }
        return Image(uiImage: image)
    }

    private func previewImage(id: String) -> UIImage? {
        guard let store = DesignStore(appGroup: Bundle.main.appGroupID) else { return nil }
        return UIImage(contentsOfFile: store.previewURL(id: id, size: size.rawValue).path)
    }

    @ViewBuilder private func message(_ text: String, systemImage: String) -> some View {
        if accessory == .circular {
            Image(systemName: systemImage)
                .font(.title3)
                .accessibilityLabel(Text(text))
        } else if accessory == .rectangular {
            Label(text, systemImage: systemImage)
                .font(.caption)
                .multilineTextAlignment(.center)
        } else {
            homeMessage(text, systemImage: systemImage)
        }
    }

    private func homeMessage(_ text: String, systemImage: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.title3)
            Text(text)
                .font(.caption)
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(.secondary)
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension WeatherSnapshotValues {
    var weatherData: WeatherData {
        WeatherData(
            place: place,
            temp: temp,
            high: high,
            low: low,
            condition: condition,
            symbol: symbol,
            hourly: hourly.map { HourlyWeather(hour: $0.hour, temp: $0.temp, symbol: $0.symbol) }
        )
    }
}

extension WidgetCalendarSnapshot {
    var contextData: CalendarContextData {
        CalendarContextData(
            events: (events ?? []).map {
                CalendarEventData(
                    title: $0.title,
                    start: $0.start,
                    end: $0.end,
                    location: $0.location,
                    isAllDay: $0.isAllDay
                )
            },
            openReminders: (openReminders ?? []).map {
                ReminderContextData(title: $0.title, dueDate: $0.dueDate)
            },
            calendarStatus: calendarStatus.rawValue,
            remindersStatus: remindersStatus.rawValue
        )
    }
}

// Duplicated from App/HealthKitFetcher.swift, which this extension target
// cannot import. Keep the two copies in sync. No HealthKit import here.
// Delegates to SharedStore displayValues(at:calendar:): nil when there are
// no metrics, no fetch time, or the snapshot is over 48 hours old; steps and
// distance are dropped once the fetch day has passed, sleep is kept.
extension WidgetHealthSnapshot {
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

// Duplicated from App/LocationFetcher.swift, which this extension target
// cannot import. Keep the two copies in sync.
extension WidgetLocationSnapshot {
    func locationData(at now: Date) -> LocationData? {
        guard let values, freshness(at: now) != .none else { return nil }
        return LocationData(
            latitude: values.latitude,
            longitude: values.longitude,
            place: values.place,
            accuracyMeters: values.accuracyMeters,
            speedMetersPerSecond: values.speedMetersPerSecond,
            altitudeMeters: values.altitudeMeters,
            courseDegrees: values.courseDegrees,
            timestamp: values.timestamp
        )
    }
}

// Duplicated from App/ContactsFetcher.swift, which this extension target
// cannot import. Keep the two copies in sync.
extension WidgetContactsSnapshot {
    var contextData: ContactsContextData {
        ContactsContextData(
            birthdays: (birthdays ?? []).map { birthday in
                BirthdayContextData(
                    name: birthday.name, nextDate: birthday.nextDate,
                    turningAge: birthday.turningAge, daysUntil: birthday.daysUntil
                )
            },
            status: status.rawValue
        )
    }
}

// Duplicated from App/MotionFetcher.swift and App/PhotoFetcher.swift,
// which this extension target cannot import. Keep the copies in sync.
extension WidgetMotionSnapshot {
    var contextData: MotionContextData? {
        guard let values, values.hasAnyMetric else { return nil }
        return MotionContextData(
            steps: values.steps,
            floorsAscended: values.floorsAscended,
            floorsDescended: values.floorsDescended,
            distanceMeters: values.distanceMeters,
            activity: values.activity,
            isStationary: values.isStationary
        )
    }
}

// Duplicated from App/FocusFetcher.swift. Keep the copies in sync.
extension WidgetFocusSnapshot {
    var contextData: FocusContextData? {
        guard let values else { return nil }
        return FocusContextData(isOn: values.displayIsOn, status: values.status)
    }
}

// Duplicated from App/MusicFetcher.swift. Keep the copies in sync.
extension WidgetMusicSnapshot {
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

// Duplicated from App/HomeFetcher.swift. Keep the copies in sync.
extension WidgetHomeSnapshot {
    var contextData: HomeContextData? {
        guard let values else { return nil }
        return HomeContextData(
            name: values.name,
            items: values.displayItems.map { item in
                let value: EvalValue?
                switch item.value {
                case .text(let text)?: value = .string(text)
                case .number(let number)?: value = .number(number)
                case nil: value = nil
                }
                return HomeItemContextData(name: item.name, room: item.room, kind: item.kind, value: value)
            },
            lightsOn: values.lightsOn,
            temperature: values.temperature,
            status: values.status
        )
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

struct SillRectangularWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: "SillRectangularWidget",
            intent: SelectRectangularDesignIntent.self,
            provider: DesignTimelineProvider<SelectRectangularDesignIntent>(size: .medium, accessory: .rectangular)
        ) { entry in
            SillWidgetView(entry: entry, size: .medium, accessory: .rectangular)
        }
        .configurationDisplayName("Sill, rectangular")
        .description("Choose a saved widget with text, an icon or a ring.")
        .supportedFamilies([.accessoryRectangular])
        .contentMarginsDisabled()
    }
}

struct SillCircularWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: "SillCircularWidget",
            intent: SelectCircularDesignIntent.self,
            provider: DesignTimelineProvider<SelectCircularDesignIntent>(size: .small, accessory: .circular)
        ) { entry in
            SillWidgetView(entry: entry, size: .small, accessory: .circular)
        }
        .configurationDisplayName("Sill, circular")
        .description("Choose a saved widget with text, an icon or a ring.")
        .supportedFamilies([.accessoryCircular])
        .contentMarginsDisabled()
    }
}
