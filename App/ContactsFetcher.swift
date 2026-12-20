import Contacts
import DataKit
import Foundation
import SharedStore
import WidgetCore

extension Notification.Name {
    static let sillContactsDidRefresh = Notification.Name("sill.contactsDidRefresh")
}

/// Read-only status for `PermissionCenter`'s `.contacts` kind. UXKit maps
/// `CNAuthorizationStatus` itself; the fetcher only needs the ok/not-ok
/// answer, collapsed to the shared `CalendarPermissionState`.
enum ContactsPermission {
    static func state() -> CalendarPermissionState {
        switch CNContactStore.authorizationStatus(for: .contacts) {
        case .authorized: return .ok
        case .notDetermined: return .notDetermined
        case .denied, .restricted: return .denied
        @unknown default: return .denied
        }
    }
}

/// Upcoming birthdays from Contacts, converted to next-occurrence dates.
/// A contact with no birthday, or an empty name, is skipped. Year-less
/// birthdays (Contacts reports year 0) get no turning age. The list is
/// sorted by days-until then name and capped at `limit`. Denied and
/// not-determined answers return normally with their status and an
/// empty list; only a failed unified-contacts fetch throws.
struct ContactsDataClient: ContactsClient {
    func fetchBirthdays(
        contactIDs: [String],
        limit: Int,
        now: Date
    ) async throws -> ContactsFetchResult {
        let status = ContactsPermission.state()
        guard status == .ok else {
            return ContactsFetchResult(birthdays: [], status: status)
        }

        let store = CNContactStore()
        let keys: [CNKeyDescriptor] = [
            CNContactGivenNameKey as CNKeyDescriptor,
            CNContactFamilyNameKey as CNKeyDescriptor,
            CNContactBirthdayKey as CNKeyDescriptor,
        ]
        let request: CNContactFetchRequest
        if contactIDs.isEmpty {
            request = CNContactFetchRequest(keysToFetch: keys)
        } else {
            // Fetch by predicate on the picked identifiers only.
            let predicate = NSPredicate(format: "identifier IN %@", contactIDs)
            request = CNContactFetchRequest(keysToFetch: keys)
            request.predicate = predicate
        }

        var values: [BirthdayValue] = []
        // VERIFY: CNContactStore.enumerateContacts(with:) throws on a
        // failed fetch; the throwing variant is used so failures record
        // as failed attempts instead of silently empty snapshots.
        try store.enumerateContacts(with: request) { contact, _ in
            guard let birthday = contact.birthday else { return }
            let name = [contact.givenName, contact.familyName]
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            guard !name.isEmpty,
                  let month = birthday.month, (1...12).contains(month),
                  let day = birthday.day, (1...31).contains(day)
            else { return }
            let calendar = Calendar.current
            let today = calendar.startOfDay(for: now)
            var components = DateComponents()
            components.month = month
            components.day = day
            components.year = calendar.component(.year, from: today)
            guard var next = calendar.date(from: components) else { return }
            if next < today {
                components.year = (components.year ?? 0) + 1
                guard let following = calendar.date(from: components) else { return }
                next = following
            }
            let daysUntil = calendar.dateComponents([.day], from: today, to: next).day ?? 0
            let turningAge: Int? = {
                // VERIFY: CNContactBirthday year 0 means year-less.
                guard let birthYear = birthday.year, birthYear > 0 else { return nil }
                return calendar.component(.year, from: next) - birthYear
            }()
            values.append(BirthdayValue(
                name: name, nextDate: next, turningAge: turningAge, daysUntil: daysUntil
            ))
        }
        values.sort {
            if $0.daysUntil != $1.daysUntil { return $0.daysUntil < $1.daysUntil }
            return $0.name < $1.name
        }
        if values.count > limit {
            values = Array(values.prefix(limit))
        }
        return ContactsFetchResult(birthdays: values, status: .ok)
    }

    /// Every contact with a name and birthday, for the picker in widget
    /// detail. Sorted by name.
    static func listContactsWithBirthdays() -> [(id: String, name: String)] {
        guard ContactsPermission.state() == .ok else { return [] }
        let keys: [CNKeyDescriptor] = [
            CNContactGivenNameKey as CNKeyDescriptor,
            CNContactFamilyNameKey as CNKeyDescriptor,
            CNContactBirthdayKey as CNKeyDescriptor,
        ]
        let request = CNContactFetchRequest(keysToFetch: keys)
        var result: [(id: String, name: String)] = []
        try? CNContactStore().enumerateContacts(with: request) { contact, _ in
            guard contact.birthday != nil else { return }
            let name = [contact.givenName, contact.familyName]
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            guard !name.isEmpty else { return }
            result.append((id: contact.identifier, name: name))
        }
        result.sort { $0.name < $1.name }
        return result
    }
}

@MainActor
final class ContactsFetcher {
    private let store: LocalStore
    private let appGroup: String?
    private let client: ContactsDataClient
    private var isRefreshing = false
    private var refreshAgainRequested = false

    init(
        store: LocalStore,
        appGroup: String?,
        client: ContactsDataClient = ContactsDataClient()
    ) {
        self.store = store
        self.appGroup = appGroup
        self.client = client
    }

    func contactsRequests() -> [ContactsFetchRequest] {
        let widgets = (try? store.fetchAll(SavedWidget.self)) ?? []
        return widgets.compactMap { widget in
            guard let design = try? JSONDecoder().decode(
                WidgetDesign.self, from: Data(widget.designJSON.utf8)
            ), let binding = design.bindings?.contacts
            else { return nil }
            return ContactsFetchRequest(
                widgetID: widget.id, contactIDs: binding.contactIDs, limit: binding.limit
            )
        }
    }

    @discardableResult
    func refreshAll() async -> ContactsRefreshReport? {
        if isRefreshing {
            refreshAgainRequested = true
            return nil
        }
        isRefreshing = true
        defer { isRefreshing = false }
        var succeeded: Set<String> = []
        var failed: Set<String> = []
        var anyRun = false
        func accumulate(_ report: ContactsRefreshReport?) {
            guard let report else { return }
            anyRun = true
            succeeded.formUnion(report.succeededWidgetIDs)
            failed.formUnion(report.failedWidgetIDs)
        }
        accumulate(await runRefreshOnce())
        while refreshAgainRequested {
            refreshAgainRequested = false
            accumulate(await runRefreshOnce())
        }
        guard anyRun else { return nil }
        return ContactsRefreshReport(
            succeededWidgetIDs: succeeded.sorted(),
            failedWidgetIDs: failed.subtracting(succeeded).sorted()
        )
    }

    private func runRefreshOnce() async -> ContactsRefreshReport? {
        guard let snapshotStore = ContactsSnapshotStore(appGroup: appGroup) else { return nil }
        let coordinator = ContactsFetchCoordinator(
            store: snapshotStore, client: client, source: "contacts"
        )
        let report = await coordinator.refresh(requests: contactsRequests())
        if !report.succeededWidgetIDs.isEmpty {
            WidgetBridge.reload()
        }
        NotificationCenter.default.post(name: .sillContactsDidRefresh, object: nil)
        return report
    }
}

extension WidgetContactsSnapshot {
    var contextData: ContactsContextData {
        ContactsContextData(
            birthdays: (birthdays ?? []).map {
                BirthdayContextData(
                    name: $0.name, nextDate: $0.nextDate,
                    turningAge: $0.turningAge, daysUntil: $0.daysUntil
                )
            },
            status: status.rawValue
        )
    }
}
