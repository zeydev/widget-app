import DesignKit
import NotifyKit
import SwiftUI
import UIKit
import UXKit
import WidgetCore

/// Per-widget notification settings for a countdown widget (#54).
///
/// Minimal surface until the generalized settings sheet (#50). This view
/// records the in-app choice and asks the scheduler to reconcile; it never
/// schedules a notification itself, and never while the OS denies permission.
struct WidgetNotificationSettings: View {
    let widgetID: String
    let widgetName: String
    let designJSON: String

    @Environment(\.theme) private var theme
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    @State private var enabled = false
    @State private var hasPlannedNotification = false
    @State private var leadMinutes = WidgetNotificationPrefs.defaultLeadMinutes
    @State private var permission: NotifyPermission = .notDetermined
    @State private var busy = false
    @State private var showPrimer = false

    var body: some View {
        if SillUITestOptions().enabled {
            EmptyView()
        } else {
            card
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Notifications")
                .font(theme.body(size: 16).weight(.semibold))
                .foregroundStyle(theme.text)
            Text("Get a heads-up when this countdown reaches zero.")
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
            Toggle("Notify at zero", isOn: toggleBinding)
                .accessibilityIdentifier("widget-notifications-toggle")
                .disabled(busy)
            if enabled && !hasPlannedNotification {
                Text("This countdown has already passed, so there is nothing to alert.")
                    .font(theme.body(size: 13))
                    .foregroundStyle(theme.textMuted)
            }
            if enabled {
                Picker("Alert before a calendar event", selection: leadBinding) {
                    Text("At start").tag(0)
                    Text("5 minutes").tag(5)
                    Text("15 minutes").tag(15)
                    Text("30 minutes").tag(30)
                    Text("1 hour").tag(60)
                }
                .accessibilityIdentifier("widget-notification-lead")
                Text("Applies to calendar widgets when they arrive.")
                    .font(theme.body(size: 13))
                    .foregroundStyle(theme.textMuted)
            }
            if permission == .denied {
                Text("Notifications are off for Sill in iOS Settings. Your widget still works. You just won’t get alerts.")
                    .font(theme.body(size: 13))
                    .foregroundStyle(theme.textMuted)
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(theme.rule, lineWidth: 1)
        }
        .task { await load() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await load() } }
        }
        .sheet(isPresented: $showPrimer) {
            NotificationPrimer(
                title: "Notify when the countdown hits zero",
                message: "Sill can alert you the moment this countdown reaches zero for this widget only. You can change this later in the widget’s settings.",
                onResult: { result in
                    showPrimer = false
                    guard let result else { return }
                    Task { @MainActor in await handlePrimerResult(result) }
                }
            )
        }
    }

    // MARK: Bindings

    private var toggleBinding: Binding<Bool> {
        Binding(
            get: { enabled },
            set: { newValue in Task { @MainActor in await setEnabled(newValue) } }
        )
    }

    private var leadBinding: Binding<Int> {
        Binding(
            get: { leadMinutes },
            set: { newValue in
                leadMinutes = newValue
                Task { @MainActor in
                    let scheduler = WidgetNotificationScheduler.shared
                    scheduler.setPrefs(
                        WidgetNotificationPrefs(enabled: enabled, leadMinutes: newValue),
                        for: widgetID
                    )
                    hasPlannedNotification = !scheduler.plannedNotifications(
                        widgetID: widgetID,
                        widgetName: widgetName,
                        designJSON: designJSON
                    ).isEmpty
                    if enabled {
                        await scheduler.reconcile(
                            widgetID: widgetID,
                            widgetName: widgetName,
                            designJSON: designJSON
                        )
                    }
                }
            }
        )
    }

    // MARK: State

    @MainActor private func load() async {
        let prefs = WidgetNotificationScheduler.shared.prefs(for: widgetID)
        enabled = prefs.enabled
        leadMinutes = prefs.leadMinutes
        permission = await Notify.permission()
        hasPlannedNotification = !WidgetNotificationScheduler.shared.plannedNotifications(
            widgetID: widgetID,
            widgetName: widgetName,
            designJSON: designJSON
        ).isEmpty
        if enabled {
            await WidgetNotificationScheduler.shared.reconcile(
                widgetID: widgetID,
                widgetName: widgetName,
                designJSON: designJSON
            )
        }
    }

    @MainActor private func setEnabled(_ newValue: Bool) async {
        guard !busy else { return }
        if !newValue {
            enabled = false
            hasPlannedNotification = false
            WidgetNotificationScheduler.shared.setPrefs(
                WidgetNotificationPrefs(enabled: false, leadMinutes: leadMinutes),
                for: widgetID
            )
            await WidgetNotificationScheduler.shared.cancelAll(widgetID: widgetID)
            return
        }
        busy = true
        defer { busy = false }
        let perm = await Notify.permission()
        permission = perm
        switch perm {
        case .authorized, .provisional:
            enableNow()
        case .notDetermined:
            // Enabled stays false until the primer grants permission.
            showPrimer = true
        case .denied:
            enabled = false
        }
    }

    @MainActor private func handlePrimerResult(_ result: NotifyPermission) async {
        switch result {
        case .authorized, .provisional:
            enableNow()
        case .denied, .notDetermined:
            enabled = false
            permission = result
        }
    }

    @MainActor private func enableNow() {
        enabled = true
        let scheduler = WidgetNotificationScheduler.shared
        scheduler.setPrefs(
            WidgetNotificationPrefs(enabled: true, leadMinutes: leadMinutes),
            for: widgetID
        )
        hasPlannedNotification = !scheduler.plannedNotifications(
            widgetID: widgetID,
            widgetName: widgetName,
            designJSON: designJSON
        ).isEmpty
        Task {
            await scheduler.reconcile(
                widgetID: widgetID,
                widgetName: widgetName,
                designJSON: designJSON
            )
        }
    }
}
