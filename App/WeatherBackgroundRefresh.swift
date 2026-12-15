import BackgroundTasks
import Foundation
import SharedStore

enum WeatherBackgroundRefresh {
    static let taskIdentifier = "com.zeydev.sill.weather-refresh"
    static let targetInterval: TimeInterval = 30 * 60

    // VERIFY: register must run before launch finishes; if system logs otherwise move to AppDelegateAdaptor.
    static func register(fetcher: WeatherFetcher?, calendarFetcher: CalendarFetcher? = nil) {
        _ = BGTaskScheduler.shared.register(forTaskWithIdentifier: taskIdentifier, using: nil) { task in
            guard let task = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            schedule()
            guard fetcher != nil || calendarFetcher != nil else {
                task.setTaskCompleted(success: false)
                return
            }
            let work = Task { @MainActor in
                await fetcher?.refreshAll()
                await calendarFetcher?.refreshAll()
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
