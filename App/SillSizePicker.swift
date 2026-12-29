import DesignKit
import Foundation
import SwiftUI
import WidgetCore

// MARK: - Size picker

struct SillSizePicker: View {
    /// The size, and whether a Home Screen widget also gets a Lock Screen version.
    let onContinue: (WidgetSizeChoice, Bool) -> Void

    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var selection: WidgetSizeChoice = .medium
    @State private var alsoLockScreen = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SillRoundButton(symbol: "xmark", label: "Close") { dismiss() }
                        .accessibilityIdentifier("close-size-picker")

                    Text("What size should it be?")
                        .font(theme.display(size: 20))
                        .foregroundStyle(theme.text)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, 12)
                    Text("Choose All three to switch sizes in the preview.")
                        .font(theme.body(size: 16))
                        .foregroundStyle(theme.textMuted)
                        .padding(.top, 6)

                    LazyVGrid(
                        columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: textSize.isAccessibilitySize ? 1 : 2),
                        spacing: 12
                    ) {
                        ForEach(WidgetSizeChoice.allCases.filter { $0 != .lockScreen }) { choice in
                            sizeCard(choice)
                        }
                    }
                    .padding(.top, 16)

                    sizeCard(.lockScreen)
                        .padding(.top, 12)

                    if selection != .lockScreen {
                        Toggle(isOn: $alsoLockScreen) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Also design it for the Lock Screen")
                                    .font(theme.body(size: 16))
                                    .foregroundStyle(theme.text)
                                Text("Part of the same build. You can also do this later.")
                                    .font(theme.body(size: 14))
                                    .foregroundStyle(theme.textMuted)
                            }
                        }
                        .tint(theme.accent)
                        .padding(.top, 16)
                        .accessibilityIdentifier("also-lock-screen")
                    }
                }
                .padding(20)
                .padding(.bottom, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // A footer below the scroll view, not a safe area inset. In a
            // sheet at accessibility sizes the inset button reported a
            // frame outside the window; the footer stays pinned to the
            // sheet bottom at every size.
            SillPrimaryButton(title: "Continue") { onContinue(selection, alsoLockScreen && selection != .lockScreen) }
                .accessibilityIdentifier("continue-size")
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(theme.background)
        }
        .presentationBackground(theme.background)
        // No custom corner radius: it rounds the bottom corners too,
        // leaving see-through triangles where the presenting screen
        // shows below the sheet. The system default rounds only the
        // top corners and sits square at the bottom edge.
        .presentationDetents(textSize.isAccessibilitySize ? [.large] : [.height(720), .large])
        .presentationDragIndicator(.visible)
    }

    private func sizeCard(_ choice: WidgetSizeChoice) -> some View {
        let isSelected = selection == choice
        return Button {
            withAnimation(Motion.out(Motion.Duration.fast, reduceMotion: reduceMotion)) {
                selection = choice
            }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                sizeDiagram(choice)
                    .frame(height: 54, alignment: .bottomLeading)
                Text(choice.title)
                    .font(theme.body(size: 17))
                    .fontWeight(.semibold)
                    .foregroundStyle(theme.text)
                    .padding(.top, 7)
                Text(subtitle(for: choice))
                    .font(theme.body(size: 14))
                    .foregroundStyle(theme.textMuted)
                    .padding(.top, 2)
            }
            .padding(11)
            .frame(maxWidth: .infinity, minHeight: 126, alignment: .topLeading)
            .background(
                (isSelected ? theme.accent.opacity(0.11) : theme.surface),
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(
                        isSelected ? theme.accent : theme.rule,
                        lineWidth: isSelected ? 2 : 1
                    )
            }
            .overlay(alignment: .topTrailing) {
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(theme.body(size: 13))
                        .fontWeight(.bold)
                        .foregroundStyle(theme.surface)
                        .frame(width: 26, height: 26)
                        .background(theme.accent, in: Circle())
                        .padding(10)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("size-\(choice.rawValue)")
        .accessibilityLabel("\(choice.title). \(subtitle(for: choice))")
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private func subtitle(for choice: WidgetSizeChoice) -> String {
        switch choice {
        case .small: "The space of four apps"
        case .medium: "The space of eight apps"
        case .large: "Half the screen"
        case .all: "Decide later"
        case .lockScreen: "A rectangle and a circle under the clock"
        }
    }

    @ViewBuilder
    private func sizeDiagram(_ choice: WidgetSizeChoice) -> some View {
        let fill = theme.textMuted.opacity(0.13)
        switch choice {
        case .small, .large:
            let side: CGFloat = choice == .small ? 32 : 54
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected(choice) ? theme.accent.opacity(0.85) : fill)
                .frame(width: side, height: side)
        case .medium:
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected(choice) ? theme.accent : fill)
                .frame(width: 69, height: 32)
        case .all:
            HStack(alignment: .bottom, spacing: 6) {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(fill)
                    .frame(width: 28, height: 28)
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(fill)
                    .frame(width: 42, height: 24)
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(fill)
                    .frame(width: 28, height: 42)
            }
        case .lockScreen:
            HStack(alignment: .bottom, spacing: 6) {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isSelected(choice) ? theme.accent : fill)
                    .frame(width: 71, height: 32)
                Circle()
                    .fill(isSelected(choice) ? theme.accent : fill)
                    .frame(width: 32, height: 32)
            }
        }
        // ponytail: blue fill on the selected card's shape mirrors the mock.
        // The selected state itself is carried by the border, check, and trait.
    }

    private func isSelected(_ choice: WidgetSizeChoice) -> Bool {
        selection == choice
    }
}
