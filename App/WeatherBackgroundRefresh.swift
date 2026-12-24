import BackgroundTasks
import Foundation
import SharedStore

enum WeatherBackgroundRefresh {
    static let taskIdentifier = "com.zeydev.sill.weather-refresh"
    static let targetInterval: TimeInterval = 30 * 60

    // VERIFY: register must run before launch finishes; if system logs otherwise move to AppDelegateAdaptor.
    // The same task also refreshes health, web, calendar, location,
    // contacts, photos, motion, Focus and music snapshots after weather, so no
    // second BG identifier is needed. Battery rides along as a cheap
    // UIKit read (no fetcher parameter needed).
    static func register(
        fetcher: WeatherFetcher?, healthFetcher: HealthFetcher? = nil,
        webFetcher: WebFetcher? = nil, calendarFetcher: CalendarFetcher? = nil,
        locationFetcher: LocationFetcher? = nil, contactsFetcher: ContactsFetcher? = nil,
        photoFetcher: PhotoFetcher? = nil, motionFetcher: MotionFetcher? = nil,
        focusFetcher: FocusFetcher? = nil, musicFetcher: MusicFetcher? = nil
    ) {
        _ = BGTaskScheduler.shared.register(forTaskWithIdentifier: taskIdentifier, using: nil) { task in
            guard let task = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            schedule()
            guard fetcher != nil || healthFetcher != nil || webFetcher != nil || calendarFetcher != nil || locationFetcher != nil || contactsFetcher != nil || photoFetcher != nil || motionFetcher != nil || focusFetcher != nil || musicFetcher != nil else {
                task.setTaskCompleted(success: false)
                return
            }
            let work = Task { @MainActor in
                // Paused widgets draw no values. Opening Sill still refreshes.
                if await WidgetPause.current().isPaused {
                    task.setTaskCompleted(success: true)
                    return
                }
                if let locationFetcher {
                    await locationFetcher.refreshAll()
                }
                if let fetcher {
                    await fetcher.refreshAll()
                }
                if let healthFetcher {
                    await healthFetcher.refreshAll()
                }
                if let webFetcher {
                    await webFetcher.refreshAll()
                }
                if let calendarFetcher {
                    await calendarFetcher.refreshAll()
                }
                if let contactsFetcher {
                    await contactsFetcher.refreshAll()
                }
                if let photoFetcher {
                    await photoFetcher.refreshAll()
                }
                if let motionFetcher {
                    await motionFetcher.refreshAll()
                }
                if let focusFetcher {
                    await focusFetcher.refreshAll()
                }
                if let musicFetcher {
                    await musicFetcher.refreshAll()
                }
                _ = BatteryReader.refresh(appGroup: Bundle.main.appGroupID)
                task.setTaskCompleted(success: !Task.isCancelled)
            }
            task.expirationHandler = { work.cancel() }
        }
    }

    // Submitting with the same identifier replaces any pending request, so no pending-check needed.
    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: taskIdentifier)
        request.earliestBeginDate = Date.now.addingTimeInterval(targetInterval)
        try? BGTaskScheduler.shared.submit(request)
    }
}
