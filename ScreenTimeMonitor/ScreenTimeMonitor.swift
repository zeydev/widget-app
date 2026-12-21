import DeviceActivity
import Foundation
import SharedStore

/// DeviceActivityMonitor extension for the Screen Time estimate. The app
/// monitors a daily schedule with one threshold event every
/// `ScreenTimeSchedule.stepMinutes` over the picked apps; this extension
/// records the highest threshold reached today in the App Group, where the
/// widget reads it. It never sees which apps were used, only that a
/// threshold passed.
///
/// Keep it small: monitor extensions run under a tight memory limit.
// VERIFY: NSExtensionPrincipalClass "$(PRODUCT_MODULE_NAME).SillScreenTimeMonitor"
// resolves this class, and the callbacks below are the iOS 16+
// DeviceActivityMonitor overrides.
final class SillScreenTimeMonitor: DeviceActivityMonitor {
    private var store: ScreenTimeSnapshotStore? {
        ScreenTimeSnapshotStore(appGroup: Bundle.main.appGroupID)
    }

    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        guard activity.rawValue == ScreenTimeSchedule.activityName, let store else { return }
        let before = store.readUsage()
        if let next = try? store.rolloverDay(at: .now), next != before {
            WidgetBridge.reload()
        }
    }

    override func eventDidReachThreshold(
        _ event: DeviceActivityEvent.Name,
        activity: DeviceActivityName
    ) {
        super.eventDidReachThreshold(event, activity: activity)
        guard activity.rawValue == ScreenTimeSchedule.activityName,
              let minutes = ScreenTimeSchedule.minutes(fromEventName: event.rawValue),
              let store
        else { return }
        let before = store.readUsage()
        // ponytail: a reload every 5 minutes of use leans on WidgetKit's own
        // reload budget to throttle; the widget may lag by its budget.
        if let next = try? store.recordThreshold(minutes: minutes, at: .now), next != before {
            WidgetBridge.reload()
        }
    }
}
