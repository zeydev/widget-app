import DataKit
import Foundation
import HomeKit
import SharedStore
import UXKit
import WidgetCore

extension Notification.Name {
    static let sillHomeDidRefresh = Notification.Name("sill.homeDidRefresh")
}

/// HomeKit gave no homes before the timeout. The coordinator keeps the
/// last values and marks them stale.
struct HomeReadTimeout: Error {}

/// Apple Home accessories read with HomeKit, read-only. HomeKit delivers
/// data only while the app runs (no background access), so this runs on
/// foreground and publish, not in the BG task. Never prompts: before the
/// primer has asked it answers `unavailable` without creating a home
/// manager. Waits for `homeManagerDidUpdateHomes` (5 s), reads each
/// relevant characteristic with `readValue` (8 s budget overall, cached
/// values after that), then maps plain readings through
/// `HomeMapper` in SharedStore.
// VERIFY: HMCharacteristic.readValue() async throws (the Swift form of
// readValue(completionHandler:)) on iOS 17.
// VERIFY: HMHome.isPrimary is deprecated since iOS 16.1 and may always be
// false; the first home is the fallback.
// VERIFY: HMCharacteristic.value is an NSNumber for power (Bool),
// temperature, humidity, lock, contact, door state and position.
struct HomeKitClient: HomeClient {
    func fetchHome(now: Date) async throws -> HomeSnapshotValues {
        try await Self.read()
    }

    @MainActor
    static func read() async throws -> HomeSnapshotValues {
        guard HomeManagerLoader.accessRequested else {
            return HomeSnapshotValues(status: HomeStatusValue.unavailable)
        }
        let loader = HomeManagerLoader.shared
        let loaded = await loader.waitForHomes(timeout: .seconds(5))
        switch loader.authorization {
        case .authorized:
            break
        case .denied, .limited:
            return HomeSnapshotValues(status: HomeStatusValue.denied)
        case .notDetermined:
            return HomeSnapshotValues(status: HomeStatusValue.unavailable)
        }
        guard loaded else { throw HomeReadTimeout() }

        let homes = loader.manager.homes
        guard let home = homes.first(where: { $0.isPrimary }) ?? homes.first else {
            return HomeSnapshotValues(status: HomeStatusValue.ok)
        }
        let accessories = home.accessories.sorted {
            ($0.room?.name ?? "", $0.name) < ($1.room?.name ?? "", $1.name)
        }
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(8))
        var inputs: [HomeAccessoryInput] = []
        for accessory in accessories {
            var readings: [HomeReading] = []
            for service in accessory.services {
                for characteristic in service.characteristics {
                    guard let type = readingType(characteristic.characteristicType) else { continue }
                    if accessory.isReachable, clock.now < deadline {
                        // A failed read keeps HomeKit's cached value.
                        try? await characteristic.readValue()
                    }
                    if let number = characteristic.value as? NSNumber {
                        readings.append(HomeReading(type: type, value: number.doubleValue))
                    }
                }
            }
            inputs.append(HomeAccessoryInput(
                name: accessory.name,
                room: accessory.room?.name,
                category: category(accessory.category.categoryType),
                readings: readings
            ))
        }
        return HomeMapper.values(homeName: home.name, accessories: inputs)
    }

    static func category(_ type: String) -> HomeAccessoryCategory {
        switch type {
        case HMAccessoryCategoryTypeLightbulb: return .lightbulb
        case HMAccessoryCategoryTypeOutlet: return .outlet
        case HMAccessoryCategoryTypeSwitch: return .switchDevice
        case HMAccessoryCategoryTypeDoorLock: return .doorLock
        case HMAccessoryCategoryTypeDoor: return .door
        case HMAccessoryCategoryTypeGarageDoorOpener: return .garageDoor
        case HMAccessoryCategoryTypeWindow: return .window
        case HMAccessoryCategoryTypeSensor: return .sensor
        case HMAccessoryCategoryTypeThermostat: return .thermostat
        default: return .other
        }
    }

    static func readingType(_ type: String) -> HomeReadingType? {
        switch type {
        case HMCharacteristicTypePowerState: return .power
        case HMCharacteristicTypeCurrentTemperature: return .temperature
        case HMCharacteristicTypeCurrentRelativeHumidity: return .humidity
        case HMCharacteristicTypeCurrentLockMechanismState: return .lockState
        case HMCharacteristicTypeContactState: return .contactState
        case HMCharacteristicTypeCurrentDoorState: return .doorState
        case HMCharacteristicTypeCurrentPosition: return .position
        default: return nil
        }
    }
}

@MainActor
final class HomeFetcher {
    private let store: LocalStore
    private let appGroup: String?
    private let client: HomeKitClient
    private var isRefreshing = false

    init(store: LocalStore, appGroup: String?, client: HomeKitClient = HomeKitClient()) {
        self.store = store
        self.appGroup = appGroup
        self.client = client
    }

    func hasHomeWidget() -> Bool {
        let widgets = (try? store.fetchAll(SavedWidget.self)) ?? []
        return widgets.contains { widget in
            let design = try? JSONDecoder().decode(WidgetDesign.self, from: Data(widget.designJSON.utf8))
            return design?.bindings?.home != nil
        }
    }

    /// True when fresh values were written, false when the read failed
    /// (last values kept as stale), nil when nothing ran. With no widget
    /// binding `home` the snapshot is removed instead.
    @discardableResult
    func refreshAll() async -> Bool? {
        guard !isRefreshing, let snapshotStore = HomeSnapshotStore(appGroup: appGroup) else { return nil }
        guard hasHomeWidget() else {
            snapshotStore.removeAll()
            return nil
        }
        isRefreshing = true
        defer { isRefreshing = false }
        let coordinator = HomeFetchCoordinator(store: snapshotStore, client: client, source: "homekit")
        let wrote = await coordinator.refresh()
        if wrote {
            WidgetBridge.reload()
        }
        NotificationCenter.default.post(name: .sillHomeDidRefresh, object: nil)
        return wrote
    }
}

extension WidgetHomeSnapshot {
    /// Duplicated in Widget/SillWidgets.swift, which cannot import the app
    /// target. Keep the two copies in sync.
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
