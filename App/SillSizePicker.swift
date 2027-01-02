import DesignKit
import Foundation
import SwiftUI
import WidgetCore

/// Let the system adapt the sheet material as it expands between detents.
struct SillSizeSheetBackground: ViewModifier {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        if #available(iOS 26, *), !reduceTransparency {
            content
        } else {
            content.presentationBackground(theme.surface)
        }
    }
}

// MARK: - Size picker

struct SillSizePicker: View {
    let onContinue: (WidgetSizeSelection) -> Void

    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var selection = WidgetSizeSelection()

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
                    Text(selection.isMixing ? "Tap each size you want to build." : "Choose a size for your Home Screen.")
                        .contentTransition(.identity)
                        .font(theme.body(size: 16))
                        .foregroundStyle(theme.textMuted)
                        .padding(.top, 6)

                    if textSize.isAccessibilitySize { mixButton.padding(.top, 12) }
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
                    if !textSize.isAccessibilitySize { mixButton.padding(.top, 12) }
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
        }
        .sensoryFeedback(.selection, trigger: selection)
        .modifier(SillSizeSheetBackground())
        .presentationDetents(textSize.isAccessibilitySize ? [.large] : [.height(604), .large])
        .presentationDragIndicator(.visible)
    }

    private func usesFullRow(_ choice: WidgetSizeChoice) -> Bool {
        choice == .all || (choice == .large && !WidgetSize.extraLarge.isAvailable)
    }

    private func sizeCard(_ choice: WidgetSizeChoice) -> some View {
        let isSelected = selection.sizes.contains(choice.initialSize)
        let keepsLastSize = selection.isMixing && isSelected && selection.sizes.count == 1
        return Button {
            selection.pick(choice)
        } label: {
            let horizontal = usesFullRow(choice) && !textSize.isAccessibilitySize
            let layout = horizontal
                ? AnyLayout(HStackLayout(alignment: .center, spacing: 14))
                : AnyLayout(VStackLayout(alignment: .leading, spacing: 7))
            layout {
                sizeDiagram(choice, selected: isSelected)
                    .frame(height: 54, alignment: .bottomLeading)
                VStack(alignment: .leading, spacing: 2) {
                    Text(choice.title)
                        .font(theme.body(size: 17).weight(.semibold))
                        .foregroundStyle(theme.text)
                    Text(subtitle(for: choice))
                        .font(theme.body(size: 14))
                        .foregroundStyle(theme.textMuted)
                }
            }
            .padding(14)
            .padding(.trailing, usesFullRow(choice) ? 28 : 0)
            .frame(maxWidth: .infinity, minHeight: usesFullRow(choice) ? 84 : 136, alignment: .leading)
            .background { selectionSurface(isSelected) }
            .overlay(alignment: .topTrailing) {
                // The check, border and count report the same change.
                // Only the diagram and fill ease into their new state.
                Image(systemName: "checkmark")
                    .font(theme.body(size: 13))
                    .fontWeight(.bold)
                    .foregroundStyle(theme.surface)
                    .frame(width: 26, height: 26)
                    .background(theme.accent, in: Circle())
                    .padding(10)
                    .opacity(isSelected ? 1 : 0)
                    .transaction { $0.animation = nil }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressButtonStyle(surface: keepsLastSize ? .none : .card))
        .accessibilityIdentifier("size-\(choice.rawValue)")
        .accessibilityLabel(spokenLabel(for: choice))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private func spokenLabel(for choice: WidgetSizeChoice) -> String {
        switch choice {
        case .small: "Small. The space of four apps"
        case .medium: "Medium. The space of eight apps"
        case .all: "Mix sizes"
        case .large, .extraLarge: "\(choice.title). \(subtitle(for: choice))"
        }
    }

    private var mixButton: some View {
        Button {
            selection.toggleMixing()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "square.grid.2x2")
                    .foregroundStyle(theme.accent)
                    .accessibilityHidden(true)
                Text("Mix sizes")
                    .font(theme.body(size: 17).weight(.semibold))
                    .foregroundStyle(theme.text)
                Spacer(minLength: 0)
                if selection.isMixing && !textSize.isAccessibilitySize {
                    Text("\(selection.sizes.count) selected")
                        .font(theme.body(size: 14))
                        .foregroundStyle(theme.textMuted)
                        .contentTransition(.identity)
                        .transition(.identity)
                        .transaction { $0.animation = nil }
                }
                ZStack {
                    Image(systemName: "circle")
                        .foregroundStyle(theme.textMuted)
                        .opacity(selection.isMixing ? 0 : 1)
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(theme.accent)
                        .opacity(selection.isMixing ? 1 : 0)
                }
                .font(.system(size: 24))
                .transaction { $0.animation = nil }
                .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 56)
            .contentShape(Rectangle())
            .background { selectionSurface(selection.isMixing) }
        }
        .buttonStyle(PressButtonStyle(surface: .card))
        .accessibilityLabel("Mix sizes")
        .accessibilityValue(selection.isMixing ? "\(selection.sizes.count) selected" : "Off")
        .accessibilityAddTraits(selection.isMixing ? [.isSelected] : [])
        .accessibilityIdentifier("size-all")
    }

    private var selectionAnimation: Animation? {
        Motion.out(Motion.Duration.exit, reduceMotion: reduceMotion)
    }

    private func selectionSurface(_ selected: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return shape
            .fill(theme.surface)
            .overlay {
                shape.fill(theme.accent)
                    .opacity(selected ? 0.11 : 0)
                    .animation(selectionAnimation, value: selected)
            }
            .overlay {
                shape.strokeBorder(selected ? theme.accent : theme.rule, lineWidth: selected ? 2 : 1)
                    .transaction { $0.animation = nil }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func subtitle(for choice: WidgetSizeChoice) -> String {
        switch choice {
        case .small: "2 × 2 apps"
        case .medium: "4 × 2 apps"
        case .large: "Half the screen"
        case .extraLarge: "The whole page"
        case .all: "Mix sizes"
        }
    }

    private func sizeDiagram(_ choice: WidgetSizeChoice, selected: Bool) -> some View {
        let size = choice.initialSize
        let height: CGFloat = size == .small || size == .medium ? 32 : 54
        let width = height * CGFloat(size.referenceWidth / size.referenceHeight)
        return RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(selected ? theme.accent.opacity(0.42) : theme.textMuted.opacity(0.18))
            .animation(selectionAnimation, value: selected)
            .frame(width: width, height: height)
            .accessibilityHidden(true)
    }
}
