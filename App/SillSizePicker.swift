import DesignKit
import Foundation
import SwiftUI
import WidgetCore

// MARK: - Size picker

struct SillSizePicker: View {
    let onContinue: (WidgetSizeChoice) -> Void

    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var selection: WidgetSizeChoice = .medium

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
                    Text("Choose a size for your Home Screen.")
                        .font(theme.body(size: 16))
                        .foregroundStyle(theme.textMuted)
                        .padding(.top, 6)

                    LazyVGrid(
                        columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: textSize.isAccessibilitySize ? 1 : 2),
                        spacing: 12
                    ) {
                        ForEach(WidgetSizeChoice.available.filter { !usesFullRow($0) }) { choice in
                            sizeCard(choice)
                        }
                    }
                    .padding(.top, 16)
                    if usesFullRow(.large) {
                        sizeCard(.large).padding(.top, 12)
                    }
                    sizeCard(.all).padding(.top, 12)
                }
                .padding(20)
                .padding(.bottom, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // A footer below the scroll view, not a safe area inset. In a
            // sheet at accessibility sizes the inset button reported a
            // frame outside the window; the footer stays pinned to the
            // sheet bottom at every size.
            SillPrimaryButton(title: "Continue") { onContinue(selection) }
                .accessibilityIdentifier("continue-size")
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(theme.surface)
        }
        .presentationBackground(theme.surface)
        // No custom corner radius: it rounds the bottom corners too,
        // leaving see-through triangles where the presenting screen
        // shows below the sheet. The system default rounds only the
        // top corners and sits square at the bottom edge.
        .presentationDetents(textSize.isAccessibilitySize ? [.large] : [.height(660), .large])
        .presentationDragIndicator(.visible)
    }

    private func usesFullRow(_ choice: WidgetSizeChoice) -> Bool {
        choice == .all || (choice == .large && !WidgetSize.extraLarge.isAvailable)
    }

    private func sizeCard(_ choice: WidgetSizeChoice) -> some View {
        let isSelected = selection == choice
        return Button {
            withAnimation(Motion.out(Motion.Duration.fast, reduceMotion: reduceMotion)) {
                selection = choice
            }
        } label: {
            let horizontal = usesFullRow(choice) && !textSize.isAccessibilitySize
            let layout = horizontal
                ? AnyLayout(HStackLayout(alignment: .center, spacing: 14))
                : AnyLayout(VStackLayout(alignment: .leading, spacing: 7))
            layout {
                sizeDiagram(choice)
                    .frame(height: choice == .all ? nil : 54, alignment: .bottomLeading)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title(for: choice))
                        .font(theme.body(size: 17).weight(.semibold))
                        .foregroundStyle(theme.text)
                    Text(subtitle(for: choice))
                        .font(theme.body(size: choice == .all ? 13 : 14))
                        .foregroundStyle(theme.textMuted)
                }
            }
            .padding(14)
            .padding(.trailing, usesFullRow(choice) && isSelected ? 28 : 0)
            .frame(maxWidth: .infinity, minHeight: usesFullRow(choice) ? 84 : 136, alignment: .leading)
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
        .accessibilityLabel(spokenLabel(for: choice))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private func spokenLabel(for choice: WidgetSizeChoice) -> String {
        switch choice {
        case .small: "Small. The space of four apps"
        case .medium: "Medium. The space of eight apps"
        case .all: "All three. Decide later"
        case .large, .extraLarge: "\(choice.title). \(subtitle(for: choice))"
        }
    }

    private func title(for choice: WidgetSizeChoice) -> String {
        choice == .all ? "Standard sizes" : choice.title
    }

    private func subtitle(for choice: WidgetSizeChoice) -> String {
        switch choice {
        case .small: "2 × 2 apps"
        case .medium: "4 × 2 apps"
        case .large: "Half the screen"
        case .extraLarge: "The whole page"
        case .all: "Small, Medium and Large"
        }
    }

    @ViewBuilder
    private func sizeDiagram(_ choice: WidgetSizeChoice) -> some View {
        switch choice {
        case .small: landscape(width: 32, height: 32)
        case .medium: landscape(width: 72, height: 32)
        case .large: landscape(width: 54, height: 54)
        case .extraLarge: landscape(width: 33, height: 54)
        case .all:
            HStack(spacing: 4) {
                landscape(width: 14, height: 14)
                landscape(width: 30, height: 14)
                landscape(width: 26, height: 26)
            }
        }
    }

    private func landscape(width: CGFloat, height: CGFloat) -> some View {
        let unit = min(width, height)
        return ZStack {
            LinearGradient(
                colors: [Color(hex: 0x9FC2FA), Color(hex: 0xEAF2FD)],
                startPoint: .top, endPoint: .bottom
            )
            Circle()
                .fill(Color(hex: 0xFFDC89))
                .frame(width: unit * 0.3)
                .offset(x: width * 0.24, y: -height * 0.24)
            Ellipse()
                .fill(Color(hex: 0x7699D8))
                .frame(width: width * 1.7, height: height)
                .rotationEffect(.degrees(13))
                .offset(x: -width * 0.39, y: height * 0.46)
            Ellipse()
                .fill(Color(hex: 0x395DB3))
                .frame(width: width * 1.6, height: height * 0.85)
                .rotationEffect(.degrees(-15))
                .offset(x: width * 0.32, y: height * 0.52)
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: unit * 0.22, style: .continuous))
        .accessibilityHidden(true)
    }
}
