import SwiftUI
import DesignKit
import NotifyKit

/// Shown before the one-time system prompt. "Not now" never calls the system prompt,
/// so the user can still say yes later. Both choices are ready with the copy.
public struct NotificationPrimer: View {
    let title: String
    let message: String
    let onResult: (NotifyPermission?) -> Void   // nil = declined in the primer

    @Environment(\.theme) private var theme
    @State private var busy = false

    public init(title: String, message: String, onResult: @escaping (NotifyPermission?) -> Void) {
        self.title = title; self.message = message; self.onResult = onResult
    }

    /// Only `.notDetermined` should see the primer.
    public static func shouldShow() async -> Bool { await Notify.permission() == .notDetermined }

    public var body: some View {
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.background)
    }

    private var content: some View {
        VStack(spacing: 16) {
            Image(systemName: "bell")
                .font(.system(size: 38))
                .foregroundStyle(theme.positive)
                .frame(width: 80, height: 80)
                .background(theme.positive.opacity(0.12), in: Circle())
                .accessibilityHidden(true)
            Text(title)
                .font(theme.display(size: 32))
                .foregroundStyle(theme.text)
                .multilineTextAlignment(.center)
            Text(message)
                .font(theme.body(size: 16))
                .foregroundStyle(theme.textMuted)
                .multilineTextAlignment(.center)
            VStack(spacing: 10) {
                Button("Enable reminders") {
                    busy = true
                    Task {
                        let result = await Notify.requestPermission()
                        busy = false
                        onResult(result)
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(busy)
                Button("Not now") { onResult(nil) }
                    .font(theme.body(size: 14).weight(.semibold))
                    .foregroundStyle(theme.textMuted)
                    .frame(minHeight: 44)
                    .disabled(busy)
            }
        }
        .padding(24)
        .fixedSize(horizontal: false, vertical: true)
    }
}
