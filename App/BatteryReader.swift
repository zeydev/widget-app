import Foundation
import SharedStore
import UIKit
import WidgetCore

/// Reads the device battery in the app process and publishes it to the
/// App Group for the widget extension (see `BatteryStore` in
/// SharedStore). Only the app can enable battery monitoring, so the
/// extension's copy is only as fresh as the last app refresh. That is
/// the honest trade: `battery.*` is a day-scale fact (low battery,
/// charging), not a live gauge. When no value has ever been published
/// the namespace is absent.
enum BatteryReader {
    /// Reads UIKit now, publishes the result, and returns it. Nil when
    /// UIKit reports the level unknown (-1) and the state unknown.
    @discardableResult
    static func refresh(appGroup: String?) -> BatteryData? {
        let device = UIDevice.current
        device.isBatteryMonitoringEnabled = true
        let rawLevel = device.batteryLevel
        let level = rawLevel >= 0 ? Double(rawLevel) : nil
        let state: String
        let isCharging: Bool
        switch device.batteryState {
        case .charging:
            state = "charging"; isCharging = true
        case .full:
            state = "full"; isCharging = true
        case .unplugged:
            state = "unplugged"; isCharging = false
        case .unknown:
            state = "unknown"; isCharging = false
        @unknown default:
            state = "unknown"; isCharging = false
        }
        guard level != nil || state != "unknown" else { return nil }
        BatteryStore.store(
            BatteryValues(level: level, isCharging: isCharging, state: state),
            appGroup: appGroup
        )
        return BatteryData(level: level, isCharging: isCharging, state: state)
    }
}
