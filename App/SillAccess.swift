import DesignKit
import SwiftUI
import UIKit
import UXKit
import WidgetCore

/// One row for each thing a design reads from the phone that still needs a
/// yes. It sits next to the widget, because without it the widget is
/// blank. Draws nothing once every answer is in.
struct SillAccessCard: View {
    let bindings: Bindings?
    let onAnswered: () -> Void

    @Environment(\.theme) private var theme
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var blocked: [PermissionKind: PermissionAuthorization] = [:]
    @State private var isAsking = false

    private var rows: [PermissionKind] { Self.needed(bindings).filter { blocked[$0] != nil } }

    var body: some View {
        VStack(spacing: 10) {
            ForEach(rows, id: \.self) { row($0) }
        }
        .task(id: bindings) { await reload() }
        .onChange(of: scenePhase) { _, phase in
            // The answer may have changed in iOS Settings.
            if phase == .active { Task { await reload() } }
        }
    }

    /// The row already says why, so iOS asks right away.
    private func ask(_ kind: PermissionKind) {
        guard !isAsking else { return }
        isAsking = true
        Task {
            if kind == .health {
                _ = await PermissionCenter.requestHealth(metrics: Self.healthMetrics(bindings))
            } else {
                _ = await PermissionCenter.request(kind)
            }
            isAsking = false
            await reload()
            if blocked[kind] == nil {
                NotificationCenter.default.post(name: .sillAccessGranted, object: nil)
                onAnswered()
            }
        }
    }

    private func row(_ kind: PermissionKind) -> some View {
        let denied = blocked[kind] == .denied
        return Button {
            if denied {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            } else {
                ask(kind)
            }
        } label: {
            HStack(spacing: 12) {
                icon(kind)
                    .frame(width: 34, height: 34)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Needs \(Self.name(kind))")
                        .font(theme.body(size: 16).weight(.semibold))
                        .foregroundStyle(theme.text)
                    Text(denied ? "It is turned off in Settings." : "Allow it to fill in your real data.")
                        .font(theme.body(size: 14))
                        .foregroundStyle(theme.textMuted)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 8)
                Text(denied ? "Settings" : "Allow")
                    .font(theme.body(size: 15).weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(theme.accent, in: Capsule())
            }
            .padding(14)
            .background(theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(theme.rule, lineWidth: 1)
            }
        }
        .buttonStyle(PressButtonStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("allow-\(kind.rawValue)")
    }

    /// The Apple app's own icon where there is one, so it is clear whose
    /// data this is.
    @ViewBuilder
    private func icon(_ kind: PermissionKind) -> some View {
        if let app = SillAppleAppIcon(kind) {
            app
        } else {
            Image(systemName: kind.systemImage)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(theme.accent)
        }
    }

    private func reload() async {
        var found: [PermissionKind: PermissionAuthorization] = [:]
        for kind in Self.needed(bindings) {
            let status: PermissionAuthorization
            if kind == .health {
                // iOS never says whether reading was refused, only whether
                // the question was answered.
                let answers = await PermissionCenter.healthStatuses(metrics: Self.healthMetrics(bindings))
                status = answers.values.contains(.notDetermined) ? .notDetermined : .authorized
            } else {
                status = await PermissionCenter.status(for: kind)
            }
            if status == .notDetermined || status == .denied { found[kind] = status }
        }
        blocked = found
    }

    private static func healthMetrics(_ bindings: Bindings?) -> Set<HealthPermissionMetric> {
        Set((bindings?.health?.metrics ?? []).compactMap { HealthPermissionMetric(rawValue: $0.rawValue) })
    }

    private static func needed(_ bindings: Bindings?) -> [PermissionKind] {
        guard let bindings else { return [] }
        var kinds: [PermissionKind] = []
        if !healthMetrics(bindings).isEmpty { kinds.append(.health) }
        if bindings.calendar != nil { kinds.append(.calendar) }
        if bindings.reminders != nil { kinds.append(.reminders) }
        if bindings.location != nil { kinds.append(.location) }
        if bindings.contacts != nil { kinds.append(.contacts) }
        if bindings.photos != nil { kinds.append(.photos) }
        if bindings.focus != nil { kinds.append(.focus) }
        if bindings.music != nil { kinds.append(.music) }
        if bindings.home != nil { kinds.append(.home) }
        return kinds
    }

    private static func name(_ kind: PermissionKind) -> String {
        switch kind {
        case .health: "Health"
        case .calendar: "your calendar"
        case .reminders: "your reminders"
        case .location: "your location"
        case .contacts: "your contacts"
        case .photos: "your photos"
        case .focus: "Focus"
        case .music: "Apple Music"
        case .home: "Apple Home"
        case .camera: "the camera"
        case .notifications: "notifications"
        }
    }
}

extension Notification.Name {
    /// A permission was granted, so every phone source reads again.
    static let sillAccessGranted = Notification.Name("sill.accessGranted")
}
