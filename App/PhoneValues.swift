import CoreMotion
import Foundation
import SharedStore
import SwiftUI
import UXKit
import WidgetCore

extension WidgetView {
    /// Every in-app drawing of a design goes through here, with the same
    /// inputs the Home Screen widget uses.
    init(
        design: WidgetDesign, size: WidgetSize,
        weather: WeatherData?, health: HealthData?, web: [String: JSONValue]?,
        phone: PhoneValues, colorScheme: ColorScheme, feedData: [String: JSONValue]? = nil,
        imageResolver: @escaping ImageResolver = { _ in nil },
        designID: String? = nil, state: WidgetInteractionState? = nil, now: Date = .now
    ) {
        let photo = phone.photos.flatMap { $0.assetID.isEmpty ? nil : design.featuringPhotoData(assetID: $0.assetID) }
        self.init(
            design: photo ?? design, size: size, now: now, timeZone: .current,
            weather: weather, health: health, web: web,
            calendarData: phone.calendar, location: phone.location, contactsData: phone.contacts,
            photosData: phone.photos, motionData: phone.motion, focusData: phone.focus,
            musicData: phone.music, homeData: phone.home, feedData: feedData, battery: phone.battery,
            colorScheme: colorScheme, imageResolver: imageResolver, designID: designID, state: state
        )
    }
}

/// Everything a widget reads from this iPhone except weather, health and web,
/// so every preview in the app draws what the Home Screen draws.
struct PhoneValues: Equatable {
    var calendar: CalendarContextData?
    var location: LocationData?
    var contacts: ContactsContextData?
    var photos: PhotoContextData?
    var motion: MotionContextData?
    var focus: FocusContextData?
    var music: MusicContextData?
    var home: HomeContextData?
    var battery: BatteryData?

    /// Resolve once per drawing so a missing container is retried on the next draw.
    static var snapshotDirectory: URL? {
        guard let group = Bundle.main.appGroupID, !group.isEmpty else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
    }

    /// What a saved widget last read, from the App Group.
    static func saved(id: String, directory: URL? = PhoneValues.snapshotDirectory) -> PhoneValues {
        // Battery uses group defaults independently of the snapshot files.
        guard let directory else { return PhoneValues(battery: storedBattery) }
        return PhoneValues(
            calendar: CalendarSnapshotStore(directory: directory).read(id: id)?.contextData,
            location: LocationSnapshotStore(directory: directory).read(id: id)?.locationData(at: .now),
            contacts: ContactsSnapshotStore(directory: directory).read(id: id)?.contextData,
            photos: PhotoSnapshotStore(directory: directory).read(id: id)?.contextData,
            motion: MotionSnapshotStore(directory: directory).read(id: id)?.contextData,
            focus: FocusSnapshotStore(directory: directory).read(id: id)?.contextData,
            music: MusicSnapshotStore(directory: directory).read(id: id)?.contextData,
            home: HomeSnapshotStore(directory: directory).read()?.contextData,
            battery: storedBattery
        )
    }

    /// Reads the sources a draft uses. Only what was already allowed is read,
    /// so this never shows a system prompt.
    static func load(_ bindings: Bindings?) async -> PhoneValues {
        async let calendar = loadCalendar(bindings)
        async let location = loadLocation(bindings)
        async let contacts = loadContacts(bindings?.contacts)
        async let focus = loadFocus(bindings)
        async let music = loadMusic(bindings?.music)
        async let photos = loadPhoto(bindings?.photos)
        async let motion = loadMotion(bindings)
        async let home = loadHome(bindings)
        return await PhoneValues(
            calendar: calendar, location: location, contacts: contacts,
            photos: photos, motion: motion, focus: focus, music: music, home: home, battery: storedBattery
        )
    }

    /// Made-up values for the pictures the AI reviews. Those leave the phone,
    /// so nothing real from Calendar, Contacts, Home, Health and so on may be
    /// in them. See "Information from your iPhone" in the privacy policy.
    static func example(now: Date = .now) -> PhoneValues {
        func hours(_ count: Double) -> Date { now.addingTimeInterval(count * 3600) }
        return PhoneValues(
            calendar: CalendarContextData(
                events: [
                    CalendarEventData(title: "Team meeting", start: hours(1), end: hours(2), location: "Room 4", isAllDay: false),
                    CalendarEventData(title: "Dentist appointment", start: hours(26), end: hours(27), location: nil, isAllDay: false),
                    CalendarEventData(title: "Dinner with friends", start: hours(52), end: hours(54), location: "Downtown", isAllDay: false),
                    CalendarEventData(title: "Project review", start: hours(75), end: hours(76), location: nil, isAllDay: false),
                ],
                openReminders: [
                    ReminderContextData(title: "Pay the electric bill", dueDate: now),
                    ReminderContextData(title: "Buy groceries", dueDate: now),
                    ReminderContextData(title: "Return library book", dueDate: hours(-30)),
                ],
                calendarStatus: "ok", remindersStatus: "ok"
            ),
            location: LocationData(
                latitude: 51.5, longitude: -0.12, place: "Example City", accuracyMeters: 20,
                speedMetersPerSecond: 0, altitudeMeters: 15, courseDegrees: 0, timestamp: now
            ),
            contacts: ContactsContextData(
                birthdays: [
                    BirthdayContextData(name: "Alex Example", nextDate: hours(72), turningAge: 30, daysUntil: 3),
                    BirthdayContextData(name: "Sam Sample", nextDate: hours(288), turningAge: 25, daysUntil: 12),
                ],
                status: "ok"
            ),
            motion: MotionContextData(steps: 6240, floorsAscended: 8, floorsDescended: 6, distanceMeters: 4300, activity: "walking", isStationary: false),
            focus: FocusContextData(isOn: true, status: "ok"),
            music: MusicContextData(
                items: [
                    MusicItemContextData(title: "Example Song", artist: "Example Artist", album: "Example Album"),
                    MusicItemContextData(title: "Second Song", artist: "Another Artist", album: "Another Album"),
                    MusicItemContextData(title: "Third Song", artist: "Example Artist", album: "Example Album"),
                ],
                status: "ok"
            ),
            home: HomeContextData(
                name: "Home",
                items: [
                    HomeItemContextData(name: "Front door", room: "Hall", kind: "lock", value: .string("Locked")),
                    HomeItemContextData(name: "Lamp", room: "Living room", kind: "light", value: .string("On")),
                ],
                lightsOn: 1, temperature: 22, status: "ok"
            ),
            battery: BatteryData(level: 0.8, isCharging: false, state: "unplugged")
        )
    }

    static let exampleHealth = HealthData(
        steps: 6240, distance: 4.3, sleepMinutes: 437, sleepAverageMinutes: 425, sleepLabel: "Last night",
        heartRate: 72, restingHeartRate: 58, hrv: 48, spo2: 98, respiratoryRate: 14, vo2Max: 42,
        activeEnergy: 380, basalEnergy: 1500, exerciseMinutes: 24, standHours: 8, weight: 70, height: 172,
        flightsClimbed: 8, walkingSpeed: 4.8, stepLength: 70, bodyMassIndex: 23.7, latestWorkoutMinutesAgo: 180,
        deepSleepMinutes: 70, remSleepMinutes: 95, coreSleepMinutes: 272, awakeMinutes: 12,
        waterLiters: 1.4, mindfulMinutes: 5, moveGoal: 500, exerciseGoal: 30, standGoal: 12,
        latestWorkoutMinutes: 32, latestWorkoutEnergy: 245, latestWorkoutName: "Run",
        daily: [
            "steps": [5120, 7340, 6890, 9210, 4380, 8120, 10240, 6480, 7920, 8350, 5760, 9630, 7110, 6240],
            "distance": [3600, 5200, 4900, 6500, 3100, 5800, 7300, 4600, 5600, 5900, 4100, 6800, 5000, 4300],
            "activeEnergy": [310, 420, 390, 510, 280, 460, 560, 370, 440, 470, 330, 530, 410, 380],
            "exerciseMinutes": [12, 28, 22, 41, 8, 30, 52, 19, 27, 33, 14, 45, 25, 24],
            "sleepMinutes": [402, 455, 390, 431, 476, 384, 437],
            "workouts": [0, 1, 0, 1, 0, 0, 1, 0, 1, 1, 0, 1, 0, 1],
            "restingHeartRate": [60, 59, 61, 58, 57, 59, 58],
            "hrv": [44, 47, 42, 51, 53, 46, 48],
        ]
    )

    private static var storedBattery: BatteryData? {
        BatteryStore.stored(appGroup: Bundle.main.appGroupID).map {
            BatteryData(level: $0.level, isCharging: $0.isCharging, state: $0.state)
        }
    }

    private static func allowed(_ kind: PermissionKind) async -> Bool {
        let status = await PermissionCenter.status(for: kind)
        return status == .authorized || status == .limited
    }

    /// Without access this still answers, with the reason as its status.
    private static func loadCalendar(_ bindings: Bindings?) async -> CalendarContextData? {
        guard bindings?.calendar != nil || bindings?.reminders != nil,
              let result = try? await EKCalendarDataClient().fetch(
                calendarID: bindings?.calendar?.calendarID,
                lookaheadDays: bindings?.calendar?.lookaheadDays ?? 7,
                needsReminders: bindings?.reminders != nil,
                now: .now
              ) else { return nil }
        return WidgetCalendarSnapshot(
            events: result.events, openReminders: result.openReminders,
            calendarStatus: result.calendarStatus, remindersStatus: result.remindersStatus,
            fetchedAt: .now, lastAttemptAt: .now, lastAttemptSucceeded: true, source: "draft"
        ).contextData
    }

    private static func loadLocation(_ bindings: Bindings?) async -> LocationData? {
        guard bindings?.location != nil, await allowed(.location),
              let values = try? await CoreLocationClient().fetchLocation() else { return nil }
        return WidgetLocationSnapshot(
            values: values, fetchedAt: .now, lastAttemptAt: .now, lastAttemptSucceeded: true, source: "draft"
        ).locationData(at: .now)
    }

    private static func loadContacts(_ binding: ContactsBinding?) async -> ContactsContextData? {
        guard let binding, await allowed(.contacts),
              let result = try? await ContactsDataClient().fetchBirthdays(
                contactIDs: binding.contactIDs, limit: binding.limit, now: .now
              ) else { return nil }
        return WidgetContactsSnapshot(
            birthdays: result.birthdays, status: result.status,
            fetchedAt: .now, lastAttemptAt: .now, lastAttemptSucceeded: true, source: "draft"
        ).contextData
    }

    private static func loadFocus(_ bindings: Bindings?) async -> FocusContextData? {
        guard bindings?.focus != nil, await allowed(.focus),
              let values = try? await IntentsFocusClient().fetchFocus(now: .now) else { return nil }
        return WidgetFocusSnapshot(
            values: values, fetchedAt: .now, lastAttemptAt: .now, lastAttemptSucceeded: true, source: "draft"
        ).contextData
    }

    private static func loadMusic(_ binding: MusicBinding?) async -> MusicContextData? {
        guard let binding, await allowed(.music),
              let values = try? await MusicKitClient().fetchMusic(mode: binding.mode, now: .now) else { return nil }
        return WidgetMusicSnapshot(
            values: values, fetchedAt: .now, lastAttemptAt: .now, lastAttemptSucceeded: true, source: "draft"
        ).contextData
    }

    /// One shared copy for drafts, replaced by the next one. Saving a widget
    /// gives it its own.
    static let draftPhotoID = "photo-draft"

    private static func loadPhoto(_ binding: PhotosBinding?) async -> PhotoContextData? {
        guard let binding, await allowed(.photos), let assets = AssetStore(appGroup: Bundle.main.appGroupID),
              let values = try? await PhotosLibraryClient.copy(mode: binding.mode, to: draftPhotoID, in: assets)
        else { return nil }
        return PhotoContextData(
            assetID: values.assetID, mode: values.mode, takenAt: values.takenAt, place: values.place
        )
    }

    private static func loadMotion(_ bindings: Bindings?) async -> MotionContextData? {
        guard bindings?.motion != nil, CMPedometer.authorizationStatus() == .authorized,
              let values = try? await CoreMotionClient().fetchMotion(now: .now) else { return nil }
        return WidgetMotionSnapshot(
            values: values, fetchedAt: .now, lastAttemptAt: .now, lastAttemptSucceeded: true, source: "draft"
        ).contextData
    }

    private static func loadHome(_ bindings: Bindings?) async -> HomeContextData? {
        guard bindings?.home != nil, await allowed(.home),
              let values = try? await HomeKitClient().fetchHome(now: .now) else { return nil }
        return WidgetHomeSnapshot(
            values: values, fetchedAt: .now, lastAttemptAt: .now, lastAttemptSucceeded: true, source: "draft"
        ).contextData
    }
}
