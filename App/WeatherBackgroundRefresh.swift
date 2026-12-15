import BackgroundTasks
import Foundation
import SharedStore

enum WeatherBackgroundRefresh {
    static let taskIdentifier = "com.zeydev.sill.weather-refresh"
    static let targetInterval: TimeInterval = 30 * 60

    // VERIFY: register must run before launch finishes; if system logs otherwise move to AppDelegateAdaptor.
    static func register(fetcher: WeatherFetcher?) {
        _ = BGTaskScheduler.shared.register(forTaskWithIdentifier: taskIdentifier, using: nil) { task in
            guard let task = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            schedule()
            guard let fetcher else {
                task.setTaskCompleted(success: false)
                return
            }
            let work = Task { @MainActor in
                await fetcher.refreshAll()
                task.setTaskCompleted(success: !Task.isCancelled)
            }
            task.expirationHandler = { work.cancel() }
        }
    }

    static func schedule() {
        BGTaskScheduler.shared.getPendingTaskRequestsWithHandler { requests in
            guard !requests.contains(where: { $0.identifier == taskIdentifier }) else { return }
            let request = BGAppRefreshTaskRequest(identifier: taskIdentifier)
            request.earliestBeginDate = Date.now.addingTimeInterval(targetInterval)
            try? BGTaskScheduler.shared.submit(request)
        }
    }
}
