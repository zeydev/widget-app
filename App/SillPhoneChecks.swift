#if SILL_TESTFLIGHT
import BillingKit
import Combine
import DataKit
import NotifyKit
import SwiftUI
import WidgetCore

/// Only the test notification touches the system notification center. Everything
/// else uses a fresh database, temporary folder and separate preferences.
@MainActor
struct SillPhoneChecks: View {
    @State private var results: [String] = []
    @State private var running = false
    @State private var deliveryID: String?
    @State private var deliveries = 0

    var body: some View {
        Section {
            Button(running ? "Checking this iPhone…" : "Run phone checks") {
                running = true
                Task { await run() }
            }
            .disabled(running)
            ForEach(results.indices, id: \.self) { index in
                Text(results[index])
            }
        } header: {
            Text("TestFlight")
        } footer: {
            Text("Keep Settings open for about 15 seconds. Uses sample chats and a simulated plan. Allow notifications for one test alert. Sync runs last using two local libraries. Your iCloud account and purchases stay untouched.")
        }
        .onReceive(NotificationCenter.default.publisher(for: .init("sill.phone-check.delivered")).receive(on: DispatchQueue.main)) { note in
            if let deliveryID, note.object as? String == deliveryID { deliveries += 1 }
        }
    }

    private func check(_ passed: Bool, _ name: String) {
        results.append((passed ? "Passed · " : "Failed · ") + name)
    }

    @MainActor
    private func run() async {
        defer { running = false }
        results = []
        let name = "sill.phone-check." + UUID().uuidString.lowercased()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        defer { try? FileManager.default.removeItem(at: root) }
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            try await draft(root.appendingPathComponent("chat.sqlite").path)
        } catch { results.append("Failed · Open or read the test chat database") }

        if let defaults = UserDefaults(suiteName: name) {
            defer { defaults.removePersistentDomain(forName: name) }
            await plan(name, defaults: defaults)
        } else { results.append("Failed · Create test preferences") }

        do { try sync(root.appendingPathComponent("sync")) }
        catch { results.append("Failed · Local sync simulation") }
        results.append("Finished. Live iCloud was not used.")
    }

    @MainActor
    private func draft(_ path: String) async throws {
        let sentence = "Show the next train home"
        let options = SillUITestOptions()
        let id: String
        do {
            let library = WidgetLibrary(store: try LocalStore(path: path), appGroup: nil)
            let chat = SillChatSession(choice: .medium, prompt: nil, testOptions: options)
            id = chat.draftID
            let saver = SillDraftAutosave(session: chat, library: library) {
                results.append("Failed · Draft write")
            }
            chat.autosave = saver
            defer { saver.close() }
            chat.prompt = sentence
            // Check the actual typing observer before the background flush.
            let deadline = Date.now.addingTimeInterval(3)
            while saver.stored == nil && Date.now < deadline {
                try await Task.sleep(for: .milliseconds(50))
            }
            check(try library.chatDraft(id: id)?.prompt == sentence, "Autosave while typing")
            chat.prompt += " in blue"
            check(saver.flush(), "Save the last edit before closing")
        }
        let library = WidgetLibrary(store: try LocalStore(path: path), appGroup: nil)
        guard let row = try library.chatDraft(id: id) else {
            check(false, "Reopen the saved chat")
            return
        }
        let recovered = SillChatSession(recovering: row, testOptions: options, billing: nil, allowance: nil)
        check(recovered.isRecovered && recovered.draftID == id && recovered.prompt == sentence + " in blue"
              && recovered.size == .medium && !recovered.isGenerating, "Recover text and size without a build")
        try library.removeDraft(id: id)
        check(try library.chatDrafts().isEmpty, "Discard the sample draft")
    }

    @MainActor
    private func plan(_ id: String, defaults: UserDefaults) async {
        let end = Date.now.addingTimeInterval(3 * 86400)
        let trial = PlanState.trial(end: end, renewal: .renews)
        let cancelled = PlanState.trial(end: end, renewal: .cancelled)
        let ledger = PlanNoticeLedger(defaults: defaults)
        ledger.observe(trial)
        check(ledger.notice?.kind == .trialStarted(end: end), "Trial started")
        ledger.dismiss()
        let next = PlanNoticeLedger(defaults: defaults)
        next.observe(trial)
        check(next.notice == nil, "No repeated notice after reopening")
        next.observe(cancelled)
        check(next.notice?.kind == .renewalCancelled(accessEnd: end, isTrial: true), "Renewal cancelled")
        next.dismiss()
        let renewal = end.addingTimeInterval(30 * 86400)
        next.observe(.paid(end: renewal, renewal: .renews))
        check(next.notice?.kind == .paidStarted(renewsOn: renewal), "Trial converted to paid")
        next.dismiss()
        next.observe(.ended(on: end))
        check(next.notice?.kind == .ended(on: end), "Plan ended")

        let scheduler = PhoneTrialScheduler()
        if await Notify.permission() == .notDetermined { await Notify.requestPermission() }
        let coordinator = TrialReminderCoordinator(id: id, scheduler: scheduler, defaults: defaults)
        let first = await coordinator.setWanted(true, state: trial)
        if first == .blocked {
            check(!(await scheduler.isPending(id: id)), "Permission blocked scheduling")
            results.append("Skipped · Delivery needs notification permission")
            return
        }
        guard case .scheduled = first else {
            check(false, "Schedule a trial reminder")
            _ = await scheduler.cancel(id: id)
            return
        }
        let repeated = await coordinator.reconcile(trial)
        let offline = await coordinator.reconcile(.unknown)
        let pending = await scheduler.isPending(id: id)
        check(first == repeated && first == offline && pending, "Keep one reminder while offline")
        let removed = await coordinator.reconcile(cancelled)
        let remains = await scheduler.isPending(id: id)
        check(removed == .idle && !remains, "Cancel and verify removal in iOS")

        // The coordinator normally chooses one hour before a short trial ends.
        // This simulated end puts that reminder eight seconds from now.
        deliveries = 0
        deliveryID = id
        let short = PlanState.trial(end: Date.now.addingTimeInterval(3608), renewal: .renews)
        let final = await coordinator.reconcile(short)
        if case let .scheduled(time) = final, (0...12).contains(time.timeIntervalSinceNow) {
            results.append("Waiting for the test alert…")
            try? await Task.sleep(for: .seconds(12))
            results.removeLast()
            let replay = await coordinator.reconcile(short)
            check(deliveries == 1, "One foreground delivery from iOS")
            check(replay == .alreadySent, "No repeat after delivery")
        } else { check(false, "Replace with the short test reminder") }
        deliveryID = nil
        check(await scheduler.cancel(id: id), "No test reminders left pending")
    }

    @MainActor
    private func sync(_ root: URL) throws {
        let a = try LocalStore(path: nil)
        let b = try LocalStore(path: nil)
        let files = FolderFiles(root: root)
        func pass(_ store: LocalStore, _ device: String) throws {
            let report = try FolderSync(
                store: store, files: files, kinds: SillCloudSync.kinds,
                assets: FolderAssets(read: { _ in nil }, write: { _, _ in throw CocoaError(.fileWriteUnknown) }),
                owner: store.ownerId, device: device, isCurrent: { true }
            ).run()
            guard report.failed == 0, report.skipped.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        }
        var sample = ChatDraft(id: UUID().uuidString.lowercased(), widgetID: nil, updatedAt: .now,
                               size: .medium, sizes: [.medium], prompt: "Blue", chat: WidgetChatState().snapshot)
        try a.save(sample)
        try pass(a, "phone")
        try pass(b, "tablet")
        check(try b.fetchAll(ChatDraft.self).first?.prompt == "Blue", "Local sync to a second library")
        sample.prompt = "Next train"
        try a.save(sample)
        sample.prompt = "At sunset"
        try b.save(sample)
        try pass(a, "phone")
        try pass(b, "tablet")
        try pass(a, "phone")
        let first = try a.fetchAll(ChatDraft.self).first?.prompt ?? ""
        let second = try b.fetchAll(ChatDraft.self).first?.prompt
        check(first == second && first.contains("Next train") && first.contains("At sunset"), "Both offline edits survive")
        try WidgetLibrary(store: a, appGroup: nil).removeDraft(id: sample.id)
        try pass(a, "phone")
        try pass(b, "tablet")
        check(try b.fetchAll(ChatDraft.self).isEmpty, "Discard syncs to both libraries")
    }
}

/// Keep the alert clearly marked as a simulation even if Sill exits during a check.
private struct PhoneTrialScheduler: TrialReminderScheduling {
    private let real = SillTrialReminderScheduler()
    func isAllowed() async -> Bool { await real.isAllowed() }
    func isPending(id: String) async -> Bool { await real.isPending(id: id) }
    func cancel(id: String) async -> Bool { await real.cancel(id: id) }
    func schedule(id: String, title: String, body: String, at date: Date) async throws {
        try await real.schedule(id: id, title: "Sill test reminder", body: "This is a test. Your plan hasn't changed.", at: date)
    }
}
#endif
