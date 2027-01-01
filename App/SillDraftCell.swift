import DesignKit
import SwiftUI
import WidgetCore

/// A widget that is being made or was left before saving. It looks like the
/// saved ones in the library and fills in as the build goes on. A tap goes
/// back to its chat.
struct SillDraftCell: View {
    let draft: SillChatSession
    let onResume: () -> Void
    let onDiscard: () -> Void

    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var confirming = false

    private var name: String {
        if let name = draft.design?.name ?? draft.turns.last?.prompt { return name }
        let typed = draft.prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        return typed.isEmpty ? draft.title : typed
    }

    private var status: String {
        if draft.isGenerating {
            return draft.steps.last { $0.status == .running }?.label ?? "Building"
        }
        if draft.errorMessage != nil { return "Stopped. Tap to try again" }
        if draft.question != nil { return "Sill has a question for you" }
        if draft.isPhotoLoading { return "Adding your photo" }
        if draft.photoProblem != nil { return "Your photo couldn't be added" }
        if draft.hasUnsent { return "Message not sent yet" }
        if draft.isEditing { return draft.hasChanges ? "Changes not saved yet" : "Chat not finished" }
        return draft.isRecovered ? "Not saved yet" : "Almost ready"
    }

    var body: some View {
        cell
            .frame(maxWidth: draft.size.tileWidth)
            .frame(maxWidth: .infinity)
    }

    private var cell: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: onResume) { preview }
                .buttonStyle(PressButtonStyle(surface: .card))
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel("\(name). \(status)")
                .accessibilityHint("Opens the chat")
                .accessibilityIdentifier("resume-draft")
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(theme.body(size: 14).weight(.medium))
                        .foregroundStyle(theme.text)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 3)
                    Text(status)
                        .font(theme.body(size: 13))
                        .foregroundStyle(draft.errorMessage != nil ? theme.danger : SillTheme().pearlLabel)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 3)
                }
                .padding(.leading, 6)
                .accessibilityHidden(true)
                Spacer(minLength: 4)
                discardButton
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var preview: some View {
        tile
            .frame(maxWidth: .infinity)
            .overlay {
                if draft.isGenerating {
                    // Several builds can be listed here. Only the open chat
                    // runs the moving mark. The status below stays live.
                    SillWorkingMark(start: nil, width: 64)
                } else if draft.design == nil {
                    Image(systemName: emptySymbol)
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(draft.errorMessage != nil ? theme.danger : SillTheme().pearlLabel)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var emptySymbol: String {
        if draft.errorMessage != nil { return "exclamationmark.triangle" }
        return draft.question != nil ? "questionmark.bubble" : "square.and.pencil"
    }

    @ViewBuilder private var tile: some View {
        if let design = draft.design {
            SillWidgetTile(
                design: design, size: draft.size, weather: draft.shownWeather ?? .missing,
                health: draft.shownHealth, web: draft.shownWeb, phone: draft.phoneValues,
                state: draft.shownState, showsChrome: true
            )
            .opacity(draft.isGenerating ? 0.55 : 1)
        } else {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(theme.surface)
                .overlay {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(theme.rule, lineWidth: 1)
                }
                .aspectRatio(draft.size.referenceWidth / draft.size.referenceHeight, contentMode: .fit)
        }
    }

    private var discardButton: some View {
        Button { confirming = true } label: {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(theme.textMuted)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressButtonStyle())
        .accessibilityLabel("Discard \(name)")
        .preference(key: SillPlanNoticeCovered.self, value: confirming)
        .confirmationDialog(
            draft.isEditing ? "Discard these changes?" : "Discard this widget?",
            isPresented: $confirming, titleVisibility: .visible
        ) {
            Button("Discard", role: .destructive, action: onDiscard)
        }
    }
}
