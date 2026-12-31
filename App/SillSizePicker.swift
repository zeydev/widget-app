import DesignKit
import Foundation
import SwiftUI
import WidgetCore

// MARK: - Size picker

struct SillSizePicker: View {
    let onContinue: (WidgetSizeSelection) -> Void

    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var selection = WidgetSizeSelection()
    private static let forecast = ExampleLibrary.design(kind: .mountTam)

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
                .background(theme.surface)
        }
        .presentationBackground(theme.surface)
        // No custom corner radius: it rounds the bottom corners too,
        // leaving see-through triangles where the presenting screen
        // shows below the sheet. The system default rounds only the
        // top corners and sits square at the bottom edge.
        .presentationDetents(textSize.isAccessibilitySize ? [.large] : [.height(604), .large])
        .presentationDragIndicator(.visible)
    }

    private func usesFullRow(_ choice: WidgetSizeChoice) -> Bool {
        choice == .all || (choice == .large && !WidgetSize.extraLarge.isAvailable)
    }

    private func sizeCard(_ choice: WidgetSizeChoice) -> some View {
        let isSelected = selection.sizes.contains(choice.initialSize)
        return Button {
            withAnimation(Motion.out(Motion.Duration.fast, reduceMotion: reduceMotion)) {
                selection.pick(choice)
            }
        } label: {
            let horizontal = usesFullRow(choice) && !textSize.isAccessibilitySize
            let layout = horizontal
                ? AnyLayout(HStackLayout(alignment: .center, spacing: 14))
                : AnyLayout(VStackLayout(alignment: .leading, spacing: 7))
            layout {
                sizeDiagram(choice)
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
        case .all: "Mix sizes"
        case .large, .extraLarge: "\(choice.title). \(subtitle(for: choice))"
        }
    }

    private var mixButton: some View {
        Button {
            withAnimation(Motion.out(Motion.Duration.fast, reduceMotion: reduceMotion)) {
                selection.toggleMixing()
            }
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
                }
                Image(systemName: selection.isMixing ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 24))
                    .foregroundStyle(selection.isMixing ? theme.accent : theme.textMuted)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 56)
            .contentShape(Rectangle())
            .background(SillTheme().chatFill, in: RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Mix sizes")
        .accessibilityValue(selection.isMixing ? "\(selection.sizes.count) selected" : "Off")
        .accessibilityAddTraits(selection.isMixing ? [.isSelected] : [])
        .accessibilityIdentifier("size-all")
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

    // Use the same forecast at each footprint, so the comparison is about
    // layout. The bundled forecast has three sizes. The full-page example
    // adds a short outlook in the remaining space.
    @ViewBuilder private func sizeDiagram(_ choice: WidgetSizeChoice) -> some View {
        let size = choice.initialSize
        let height: CGFloat = size == .small || size == .medium ? 34 : 54
        let width = height * CGFloat(size.referenceWidth / size.referenceHeight)
        if let sample = Self.forecast {
            VStack(spacing: 0) {
                SillWidgetTile(design: sample, size: size == .extraLarge ? .large : size)
                    .frame(width: width)
                if size == .extraLarge {
                    VStack(spacing: 1) {
                        ForEach(["Fri   53\u{00B0}", "Sat   56\u{00B0}", "Sun  54\u{00B0}"], id: \.self) { day in
                            Text(day).font(.system(size: 4, weight: .medium))
                        }
                    }
                    .foregroundStyle(theme.text)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(SillTheme().pearlWash)
                }
            }
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: min(width, height) * 0.18))
            .accessibilityHidden(true)
            .allowsHitTesting(false)
        }
    }
}
