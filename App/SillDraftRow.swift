import DesignKit
import SwiftUI

/// A chat that was left before saving. It shows what the build is doing now,
/// and a tap goes back to it.
struct SillDraftRow: View {
    let draft: SillChatSession
    let onResume: () -> Void
    let onDiscard: () -> Void

    @Environment(\.theme) private var theme
    @State private var confirming = false

    private var name: String {
        draft.design?.name ?? draft.turns.last?.prompt ?? draft.title
    }

    private var status: String {
        if draft.isGenerating {
            return draft.steps.last { $0.status == .running }?.label ?? "Building"
        }
        if draft.errorMessage != nil { return "Stopped. Tap to try again" }
        if draft.question != nil { return "Sill has a question for you" }
        return draft.isEditing ? "Changes not saved yet" : "Ready. Not saved yet"
    }

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onResume) {
                HStack(spacing: 12) {
                    icon.frame(width: 24, height: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name)
                            .font(theme.body(size: 16).weight(.semibold))
                            .foregroundStyle(theme.text)
                            .lineLimit(1)
                        Text(status)
                            .font(theme.body(size: 13))
                            .foregroundStyle(theme.textMuted)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
                .multilineTextAlignment(.leading)
                .padding(.leading, 16)
                .padding(.vertical, 12)
                .frame(minHeight: 60)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressButtonStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("\(name). \(status)")
            .accessibilityHint("Opens the chat")
            .accessibilityIdentifier("resume-draft")

            Button { confirming = true } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.textMuted)
                    .frame(width: 48, height: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressButtonStyle())
            .accessibilityLabel("Discard \(name)")
            .confirmationDialog(
                draft.isEditing ? "Discard these changes?" : "Discard this widget?",
                isPresented: $confirming, titleVisibility: .visible
            ) {
                Button("Discard", role: .destructive, action: onDiscard)
            }
        }
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(theme.rule, lineWidth: 1)
        }
    }

    @ViewBuilder private var icon: some View {
        if draft.isGenerating {
            ProgressView().tint(theme.accent)
        } else {
            Image(systemName: draft.errorMessage != nil ? "exclamationmark.triangle"
                : draft.question != nil ? "questionmark.bubble" : "checkmark.circle")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(draft.errorMessage != nil ? theme.danger : theme.accent)
        }
    }
}
