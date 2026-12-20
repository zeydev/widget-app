import Foundation

/// One widget's contacts fetch need: the widget id plus the contact ids
/// the user picked in widget detail. An empty `contactIDs` means "all
/// upcoming birthdays" (the widget-detail toggle off).
public struct ContactsFetchRequest: Equatable, Sendable, Hashable {
    public var widgetID: String
    public var contactIDs: [String]
    public var limit: Int

    public init(widgetID: String, contactIDs: [String], limit: Int) {
        self.widgetID = widgetID
        self.contactIDs = contactIDs
        self.limit = limit
    }
}

/// The fetch deduplication key: widgets bound to the same contact set
/// with the same limit share one fetch. The widget id is caller data,
/// not part of the key.
private struct ContactsFetchKey: Hashable {
    var contactIDsKey: String
    var limit: Int

    init(_ request: ContactsFetchRequest) {
        contactIDsKey = request.contactIDs.sorted().joined(separator: ",")
        limit = request.limit
    }
}

/// One fetch's result: the birthday list plus the permission answer. A
/// denied or not-determined answer comes back as a normal result with an
/// empty list and its status set; only a real fetch failure throws.
public struct ContactsFetchResult: Equatable, Sendable {
    public var birthdays: [BirthdayValue]
    public var status: CalendarPermissionState

    public init(birthdays: [BirthdayValue], status: CalendarPermissionState) {
        self.birthdays = birthdays
        self.status = status
    }
}

/// Fetches upcoming birthdays from Contacts. Implemented by the app
/// target with Contacts; kept a protocol here so SharedStore stays
/// Foundation-only and the coordinator is testable with a fake. Denied
/// and not-determined answers return normally with the status set;
/// throw only on a real fetch failure.
public protocol ContactsClient: Sendable {
    func fetchBirthdays(
        contactIDs: [String],
        limit: Int,
        now: Date
    ) async throws -> ContactsFetchResult
}

/// The outcome of a `refresh`: which widgets got fresh values and which
/// kept their previous snapshot (marked as a failed attempt). Both lists
/// sorted.
public struct ContactsRefreshReport: Equatable, Sendable {
    public var succeededWidgetIDs: [String]
    public var failedWidgetIDs: [String]

    public init(succeededWidgetIDs: [String], failedWidgetIDs: [String]) {
        self.succeededWidgetIDs = succeededWidgetIDs
        self.failedWidgetIDs = failedWidgetIDs
    }
}

/// Fetches birthdays for a set of widgets, deduplicating by contact set
/// and limit, and records the outcome per widget in
/// `ContactsSnapshotStore`.
///
/// Groups run sequentially in first-seen key order. A failed fetch
/// records a failed attempt for every widget in the group and keeps
/// their last values.
public struct ContactsFetchCoordinator: Sendable {
    public let store: ContactsSnapshotStore
    public let client: any ContactsClient
    public let source: String

    public init(store: ContactsSnapshotStore, client: any ContactsClient, source: String = "contacts") {
        self.store = store
        self.client = client
        self.source = source
    }

    public func refresh(
        requests: [ContactsFetchRequest],
        at now: Date = .now
    ) async -> ContactsRefreshReport {
        var keysInOrder: [ContactsFetchKey] = []
        var groups: [ContactsFetchKey: [ContactsFetchRequest]] = [:]
        for request in requests {
            let key = ContactsFetchKey(request)
            if groups[key] == nil {
                keysInOrder.append(key)
                groups[key] = []
            }
            groups[key]?.append(request)
        }

        var succeeded: [String] = []
        var failed: [String] = []

        for key in keysInOrder {
            if Task.isCancelled { break }
            guard let group = groups[key], let first = group.first else { continue }
            do {
                let result = try await client.fetchBirthdays(
                    contactIDs: first.contactIDs,
                    limit: first.limit,
                    now: now
                )
                for request in group {
                    do {
                        _ = try store.recordSuccess(
                            id: request.widgetID,
                            birthdays: result.birthdays,
                            status: result.status,
                            at: now,
                            source: source
                        )
                        succeeded.append(request.widgetID)
                    } catch {
                        failed.append(request.widgetID)
                    }
                }
            } catch {
                for request in group {
                    _ = try? store.recordFailure(id: request.widgetID, at: now)
                    failed.append(request.widgetID)
                }
            }
        }

        return ContactsRefreshReport(
            succeededWidgetIDs: succeeded.sorted(),
            failedWidgetIDs: failed.sorted()
        )
    }
}
