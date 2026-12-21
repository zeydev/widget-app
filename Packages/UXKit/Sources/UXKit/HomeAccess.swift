import Foundation
import HomeKit

/// Owns the app's one `HMHomeManager` and records when HomeKit has loaded
/// homes or answered the permission question. HomeKit delivers data only
/// while the app runs, and creating a manager can show the Home prompt,
/// so nothing touches `shared` until the primer has asked
/// (`accessRequested`). Shared by `PermissionCenter` and the app's
/// home fetcher.
@MainActor
public final class HomeManagerLoader: NSObject, HMHomeManagerDelegate {
    public static let accessRequestedKey = "sill.home.accessRequested"

    /// True once the primer has asked for Home access on this device.
    public static var accessRequested: Bool {
        UserDefaults.standard.bool(forKey: accessRequestedKey)
    }

    public static func markAccessRequested() {
        UserDefaults.standard.set(true, forKey: accessRequestedKey)
    }

    /// Created on first use, which may show the Home prompt.
    public static let shared = HomeManagerLoader()

    public let manager: HMHomeManager
    public private(set) var homesLoaded = false
    public private(set) var authorizationUpdated = false

    public override init() {
        manager = HMHomeManager()
        super.init()
        manager.delegate = self
    }

    // VERIFY: HMHomeManager.authorizationStatus (iOS 13+) is an option set
    // of .determined, .restricted and .authorized.
    public var authorization: PermissionAuthorization {
        let status = manager.authorizationStatus
        if status.contains(.authorized) { return .authorized }
        if status.contains(.restricted) || status.contains(.determined) { return .denied }
        return .notDetermined
    }

    /// Polls until `condition` holds or `timeout` passes, so a delegate
    /// callback that never comes (denied access, no homes) cannot hang a
    /// refresh. True when the condition held.
    public func wait(timeout: Duration, until condition: () -> Bool) async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        while !condition() {
            if clock.now >= deadline || Task.isCancelled { return false }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return true
    }

    /// Waits for the first `homeManagerDidUpdateHomes`.
    public func waitForHomes(timeout: Duration) async -> Bool {
        await wait(timeout: timeout) { homesLoaded }
    }

    // VERIFY: HomeKit calls these on the main queue; the hop keeps the
    // state main-actor isolated either way.
    nonisolated public func homeManagerDidUpdateHomes(_ manager: HMHomeManager) {
        Task { @MainActor in self.homesLoaded = true }
    }

    nonisolated public func homeManager(_ manager: HMHomeManager, didUpdate status: HMHomeManagerAuthorizationStatus) {
        Task { @MainActor in self.authorizationUpdated = true }
    }
}
