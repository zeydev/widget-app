import DesignKit
import Foundation
import SwiftUI
import WidgetCore

// B1 library, size picker, and saved widget detail.
// These views own layout only. The parent owns navigation, loading, and every
// persistence call, and passes results in through the closures below.

// MARK: - Library

struct SillLibraryScreen: View {
    let widgets: [SavedWidget]
    let problem: String?
    let onReload: () -> Void
    let onCreate: (String?) -> Void
    let onOpen: (String) -> Void

    @Environment(\.theme) private var theme
    @State private var designsByID: [String: WidgetDesign] = [:]
    @State private var sampleDesign: WidgetDesign?

    private let suggestions = [
        "A countdown to the weekend",
        "The moon tonight",
        "My next class",
        "Tide at Bolinas",
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                if let problem {
                    problemCard(problem)
                        .padding(.top, 16)
                }
                if widgets.isEmpty {
                    emptyContent
                } else {
                    populatedContent
                        .padding(.top, 20)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(theme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if widgets.isEmpty {
                SillPrimaryButton(title: "Make a widget") { onCreate(nil) }
                    .accessibilityIdentifier("create-widget")
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(theme.background)
            }
        }
        .refreshable { onReload() }
        .onAppear {
            rebuildDesigns(widgets)
            loadSample()
        }
        .onChange(of: widgets) { _, newWidgets in
            rebuildDesigns(newWidgets)
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Spacer()
                SillRoundButton(symbol: "plus", label: "Create a widget") { onCreate(nil) }
                    .accessibilityIdentifier(widgets.isEmpty ? "create-widget-top-empty" : "create-widget")
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Widgets")
                    .font(.largeTitle.bold())
                    .foregroundStyle(theme.text)
                    .accessibilityAddTraits(.isHeader)
                if !widgets.isEmpty {
                    Text("\(widgets.count) saved")
                        .font(theme.body(size: 15))
                        .foregroundStyle(theme.textMuted)
                }
            }
        }
        .frame(minHeight: 44)
    }

    private func problemCard(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(message)
                .font(theme.body(size: 15))
                .foregroundStyle(theme.danger)
            Button("Try again") { onReload() }
                .font(theme.body(size: 15))
                .fontWeight(.semibold)
                .foregroundStyle(theme.accent)
                .frame(minHeight: 44)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    // MARK: Empty state

    private var emptyContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            emptyHero
                .padding(.top, 70)
            Text("No widgets yet")
                .font(theme.body(size: 17))
                .fontWeight(.semibold)
                .foregroundStyle(theme.text)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 22)
            Text("Describe one in a sentence. Sill builds it while you watch.")
                .font(theme.body(size: 16))
                .foregroundStyle(theme.textMuted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 4)
                .padding(.horizontal, 24)

            Spacer(minLength: 112)

            Text("Try one of these")
                .font(theme.body(size: 15))
                .foregroundStyle(theme.textMuted)
                .padding(.bottom, 12)
            FlowLayout(spacing: 10) {
                ForEach(suggestions, id: \.self) { prompt in
                    Button { onCreate(prompt) } label: {
                        Text(prompt)
                            .font(theme.body(size: 16))
                            .foregroundStyle(theme.text)
                            .padding(.horizontal, 16)
                            .frame(minHeight: 44)
                            .background(theme.surface, in: Capsule())
                            .shadow(color: .black.opacity(0.05), radius: 4, y: 1)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Create a widget: \(prompt)")
                }
            }
        }
    }

    private var emptyHero: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(theme.textMuted.opacity(0.55), style: StrokeStyle(lineWidth: 1.5, dash: [7, 6]))
                .frame(width: 122, height: 106)
                .offset(x: -38, y: 10)
            if let sampleDesign {
                SillWidgetTile(design: sampleDesign, size: .small)
                    .frame(width: 102)
                    .offset(x: 49, y: -8)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 128)
        .accessibilityHidden(true)
    }

    // MARK: Populated state

    private var populatedContent: some View {
        VStack(alignment: .leading, spacing: 28) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                switch row {
                case let .pair(first, second):
                    HStack(alignment: .top, spacing: 12) {
                        widgetCell(first)
                        if let second {
                            widgetCell(second)
                        } else {
                            Color.clear
                        }
                    }
                case let .full(widget):
                    widgetCell(widget)
                }
            }
        }
    }

    private enum LibraryRow {
        case pair(SavedWidget, SavedWidget?)
        case full(SavedWidget)
    }

    /// Small-only widgets pair up in order. Medium and large widgets, and any
    /// design that does not decode, take a full width row on their own.
    private var rows: [LibraryRow] {
        var result: [LibraryRow] = []
        var index = widgets.startIndex
        while index < widgets.endIndex {
            let widget = widgets[index]
            if displaySize(for: widget) == .small {
                let next = widgets.index(after: index)
                if next < widgets.endIndex, displaySize(for: widgets[next]) == .small {
                    result.append(.pair(widget, widgets[next]))
                    index = widgets.index(next, offsetBy: 1)
                } else {
                    result.append(.pair(widget, nil))
                    index = next
                }
            } else {
                result.append(.full(widget))
                index = widgets.index(after: index)
            }
        }
        return result
    }

    @ViewBuilder
    private func widgetCell(_ widget: SavedWidget) -> some View {
        Button { onOpen(widget.id) } label: {
            VStack(alignment: .leading, spacing: 8) {
                if let design = designsByID[widget.id], let size = displaySize(for: widget) {
                    SillWidgetTile(design: design, size: size)
                } else {
                    // The design did not decode. Keep the row tappable so the
                    // detail screen can say what is wrong.
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(theme.surface)
                        .overlay {
                            Text(widget.name)
                                .font(theme.body(size: 16))
                                .fontWeight(.semibold)
                                .foregroundStyle(theme.text)
                                .padding(16)
                        }
                        .aspectRatio(2.14, contentMode: .fit)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(widget.name)
                        .font(theme.body(size: 16))
                        .fontWeight(.semibold)
                        .foregroundStyle(theme.text)
                        .lineLimit(2)
                    Text(caption(for: widget))
                        .font(theme.body(size: 13))
                        .foregroundStyle(theme.textMuted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("saved-widget")
        .accessibilityLabel(accessibilityLabel(for: widget))
        .accessibilityHint("Opens the widget detail")
    }

    private func caption(for widget: SavedWidget) -> String {
        let sizeName = displaySize(for: widget)?.title ?? "Widget"
        return "\(sizeName) · \(editedDescription(widget.updatedAt))"
    }

    private func accessibilityLabel(for widget: SavedWidget) -> String {
        let sizeName = displaySize(for: widget)?.title ?? "Widget"
        return "\(widget.name), \(sizeName) widget, \(editedDescription(widget.updatedAt))"
    }

    // MARK: Decoding and size choice

    private func rebuildDesigns(_ widgets: [SavedWidget]) {
        var decoded: [String: WidgetDesign] = [:]
        for widget in widgets {
            if let design = try? JSONDecoder().decode(
                WidgetDesign.self, from: Data(widget.designJSON.utf8)
            ) {
                decoded[widget.id] = design
            }
        }
        designsByID = decoded
    }

    private func loadSample() {
        guard sampleDesign == nil else { return }
        let examples = ExampleLibrary.load()
        sampleDesign =
            examples.first(where: { $0.id == "mount-tam" })?.design
            ?? examples.first(where: { $0.design.layout(for: .small) != nil })?.design
    }

    /// The size a design shows at in the library and first opens at in the
    /// detail. Medium wins when the design has it, because a single design
    /// made for all sizes reads best as a full row. A small-only design pairs
    /// up in the grid. Anything else falls back to what exists.
    private func displaySize(for widget: SavedWidget) -> WidgetSize? {
        guard let design = designsByID[widget.id] else { return nil }
        return SillWidgetSizes.preferred(in: design)
    }
}

private enum SillWidgetSizes {
    static func preferred(in design: WidgetDesign) -> WidgetSize {
        if design.layout(for: .medium) != nil { return .medium }
        if design.layout(for: .small) != nil { return .small }
        return .large
    }

    static func available(in design: WidgetDesign) -> [WidgetSize] {
        WidgetSize.allCases.filter { design.layout(for: $0) != nil }
    }
}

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
                        .font(.title3.bold())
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
                        ForEach(WidgetSizeChoice.allCases) { choice in
                            sizeCard(choice)
                        }
                    }
                    .padding(.top, 16)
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
                .background(theme.background)
        }
        .presentationBackground(theme.background)
        .presentationCornerRadius(34)
        .presentationDetents(textSize.isAccessibilitySize ? [.large] : [.height(520), .large])
        .presentationDragIndicator(.visible)
    }

    private func sizeCard(_ choice: WidgetSizeChoice) -> some View {
        let isSelected = selection == choice
        return Button {
            withAnimation(Motion.spring(.pressSubtle, reduceMotion: reduceMotion)) {
                selection = choice
            }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                sizeDiagram(choice)
                    .frame(height: 54, alignment: .leading)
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
            .frame(maxWidth: .infinity, minHeight: 126, alignment: .leading)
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
        case .medium: "A full row"
        case .large: "Half the screen"
        case .all: "Pick one when you place it"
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
        }
        // ponytail: blue fill on the selected card's shape mirrors the mock.
        // The selected state itself is carried by the border, check, and trait.
    }

    private func isSelected(_ choice: WidgetSizeChoice) -> Bool {
        selection == choice
    }
}

// MARK: - Widget detail

struct SillWidgetDetail: View {
    let widget: SavedWidget
    let createdAt: Date?
    let onEdit: (WidgetSize) -> Void
    let onPreview: (WidgetSize) -> Void
    let onGuide: (WidgetSize) -> Void
    let onDelete: () -> Void

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var design: WidgetDesign?
    @State private var selectedSize: WidgetSize?
    @State private var showDeleteConfirmation = false

    private var availableSizes: [WidgetSize] {
        guard let design else { return [] }
        return SillWidgetSizes.available(in: design)
    }

    private var size: WidgetSize {
        if let selectedSize, availableSizes.contains(selectedSize) {
            return selectedSize
        }
        if let design {
            return SillWidgetSizes.preferred(in: design)
        }
        return .medium
    }

    var body: some View {
        // The parent owns navigation. It pushes this view, so the system back
        // button and the inline title come from the navigation stack.
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                preview
                if availableSizes.count > 1 {
                    sizePicker
                        .padding(.top, 16)
                }
                actions
                    .padding(.top, 20)
                Text("Edits reach your Home Screen after you save.")
                    .font(theme.body(size: 13))
                    .foregroundStyle(theme.textMuted)
                    .padding(.top, 10)
                metaCard
                    .padding(.top, 16)
                deleteRow
                    .padding(.top, 20)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(theme.background)
        .navigationTitle(widget.name)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { reloadDesign() }
        .onChange(of: widget.id) { _, _ in
            selectedSize = nil
            reloadDesign()
        }
        .onChange(of: widget.designJSON) { _, _ in
            reloadDesign()
        }
        .alert(
            "Delete \(widget.name)?",
            isPresented: $showDeleteConfirmation
        ) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) { onDelete() }
                .accessibilityIdentifier("confirm-delete-widget")
        } message: {
            Text(
                "This deletes the widget and its chat for good. "
                    + "You cannot undo it. If it is on your Home Screen, "
                    + "that spot will say the widget was removed."
            )
        }
    }

    // MARK: Preview

    @ViewBuilder
    private var preview: some View {
        if let design, design.layout(for: size) != nil {
            SillWidgetTile(design: design, size: size)
                .frame(maxWidth: .infinity, alignment: .center)
                .frame(maxWidth: size == .small ? 220 : .infinity)
                .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(widget.name) preview, \(size.title)")
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text("This widget could not be drawn.")
                    .font(theme.body(size: 16))
                    .fontWeight(.semibold)
                    .foregroundStyle(theme.text)
                Text("Its saved design no longer decodes. You can delete it below, or edit it to replace the design.")
                    .font(theme.body(size: 15))
                    .foregroundStyle(theme.textMuted)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }

    private var sizePicker: some View {
        Picker("Widget size", selection: sizeBinding) {
            ForEach(availableSizes, id: \.rawValue) { available in
                Text(available.title).tag(available as WidgetSize?)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .accessibilityIdentifier("detail-size")
        .accessibilityLabel("Widget size")
        .frame(maxWidth: 340)
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private var sizeBinding: Binding<WidgetSize?> {
        Binding(
            get: { size },
            set: { newValue in
                withAnimation(Motion.spring(.pressSubtle, reduceMotion: reduceMotion)) {
                    selectedSize = newValue
                }
            }
        )
    }

    // MARK: Actions

    private var actions: some View {
        VStack(spacing: 0) {
            actionRow(
                symbol: "pencil",
                title: "Edit in chat",
                identifier: "edit-widget"
            ) { onEdit(size) }
            divider
            actionRow(
                symbol: "iphone",
                title: "Preview on Home Screen",
                identifier: "open-preview"
            ) { onPreview(size) }
            divider
            actionRow(
                symbol: "plus.app",
                title: "Add to Home Screen",
                identifier: "add-to-home-screen"
            ) { onGuide(size) }
        }
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(theme.rule, lineWidth: 1)
        }
    }

    private func actionRow(
        symbol: String, title: String, identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(theme.body(size: 17))
                    .foregroundStyle(theme.accent)
                    .frame(width: 28, height: 28)
                    .accessibilityHidden(true)
                Text(title)
                    .font(theme.body(size: 17))
                    .foregroundStyle(theme.text)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(theme.body(size: 13))
                    .fontWeight(.semibold)
                    .foregroundStyle(theme.textMuted)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }

    // MARK: Meta and delete

    private var metaCard: some View {
        VStack(spacing: 0) {
            metaRow(title: "Created", value: createdText)
            divider
            metaRow(title: "Last edited", value: lastEditedText)
        }
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(theme.rule, lineWidth: 1)
        }
    }

    private func metaRow(title: String, value: String) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(theme.body(size: 16))
                .foregroundStyle(theme.text)
            Spacer(minLength: 8)
            Text(value)
                .font(theme.body(size: 16))
                .foregroundStyle(theme.textMuted)
                .multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .accessibilityElement(children: .combine)
    }

    private var deleteRow: some View {
        Button { showDeleteConfirmation = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "trash")
                    .font(theme.body(size: 16))
                    .foregroundStyle(theme.danger)
                    .frame(width: 28, height: 28)
                    .accessibilityHidden(true)
                Text("Delete widget")
                    .font(theme.body(size: 17))
                    .foregroundStyle(theme.danger)
                Spacer(minLength: 8)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(theme.rule, lineWidth: 1)
        }
        .accessibilityIdentifier("delete-widget")
        .accessibilityHint("Asks you to confirm before deleting")
    }

    private var divider: some View {
        Divider()
            .background(theme.rule)
            .padding(.leading, 16)
    }

    // MARK: Dates

    private var createdText: String {
        guard let createdAt else { return "Unknown" }
        return monthDay(createdAt)
    }

    private var lastEditedText: String {
        let date = widget.updatedAt
        if Calendar.current.isDateInToday(date) {
            return "Today, \(time(date))"
        }
        if Calendar.current.isDateInYesterday(date) {
            return "Yesterday, \(time(date))"
        }
        return "\(monthDay(date)), \(time(date))"
    }

    private func monthDay(_ date: Date) -> String {
        let formatter = DateFormatter()
        let template = Calendar.current.isDate(date, equalTo: .now, toGranularity: .year)
            ? "MMMd"
            : "MMMd yyyy"
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter.string(from: date)
    }

    private func time(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("jmm")
        return formatter.string(from: date)
    }

    private func reloadDesign() {
        design = try? JSONDecoder().decode(
            WidgetDesign.self, from: Data(widget.designJSON.utf8)
        )
        if let selectedSize, !availableSizes.contains(selectedSize) {
            self.selectedSize = nil
        }
    }
}

// MARK: - Dates shared by the library captions

private func editedDescription(_ date: Date) -> String {
    if Calendar.current.isDateInToday(date) {
        return "edited today"
    }
    if Calendar.current.isDateInYesterday(date) {
        return "edited yesterday"
    }
    let formatter = DateFormatter()
    formatter.setLocalizedDateFormatFromTemplate("MMMd")
    return "edited \(formatter.string(from: date))"
}

// MARK: - Flow layout for the suggestion pills

private struct FlowLayout: Layout {
    var spacing: CGFloat = 10

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let rows = layoutRows(proposal: proposal, subviews: subviews)
        let height = rows.map { row in row.reduce(CGFloat.zero) { max($0, $1.height) } }
            .reduce(CGFloat.zero, +)
            + CGFloat(max(rows.count - 1, 0)) * spacing
        return CGSize(
            width: proposal.width ?? rows.map { $0.reduce(CGFloat.zero) { $0 + $1.width } }
                .max() ?? .zero,
            height: height
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        let rows = layoutRows(proposal: proposal, subviews: subviews)
        var y = bounds.minY
        for row in rows.enumerated() {
            var x = bounds.minX
            let rowHeight = row.element.map(\.height).max() ?? .zero
            for (offset, size) in row.element.enumerated() {
                let index = rowIndex(forRow: row.offset, offsetInRow: offset, rows: rows)
                subviews[index].place(
                    at: CGPoint(x: x, y: y),
                    proposal: ProposedViewSize(size)
                )
                x += size.width + spacing
            }
            y += rowHeight + spacing
        }
    }

    private func rowIndex(forRow row: Int, offsetInRow: Int, rows: [[CGSize]]) -> Int {
        rows[..<row].reduce(0) { $0 + $1.count } + offsetInRow
    }

    private func layoutRows(proposal: ProposedViewSize, subviews: Subviews) -> [[CGSize]] {
        let maxWidth = proposal.width ?? .infinity
        var rows: [[CGSize]] = []
        var current: [CGSize] = []
        var currentWidth: CGFloat = 0
        for subview in subviews {
            let ideal = subview.sizeThatFits(.unspecified)
            let size = ideal.width > maxWidth
                ? subview.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
                : ideal
            let needed = current.isEmpty ? size.width : currentWidth + spacing + size.width
            if needed <= maxWidth || current.isEmpty {
                current.append(size)
                currentWidth = needed
            } else {
                rows.append(current)
                current = [size]
                currentWidth = size.width
            }
        }
        if !current.isEmpty { rows.append(current) }
        return rows
    }
}

// MARK: - Previews

#Preview("Library empty") {
    SillLibraryScreen(widgets: [], problem: nil, onReload: {}, onCreate: { _ in }, onOpen: { _ in })
}

#Preview("Library populated") {
    SillLibraryScreen(
        widgets: [SillLibraryPreviewFixtures.weatherWidget],
        problem: nil,
        onReload: {},
        onCreate: { _ in },
        onOpen: { _ in }
    )
}

#Preview("Size picker") {
    SillSizePicker(onContinue: { _ in })
}

#Preview("Widget detail") {
    NavigationStack {
        SillWidgetDetail(
            widget: SillLibraryPreviewFixtures.weatherWidget,
            createdAt: .now,
            onEdit: { _ in },
            onPreview: { _ in },
            onGuide: { _ in },
            onDelete: {}
        )
    }
}

private enum SillLibraryPreviewFixtures {
    static var weatherWidget: SavedWidget {
        let weather = ExampleLibrary.load().first(where: { $0.id == "weather" })
        return SavedWidget(
            id: "preview-weather",
            name: weather?.name ?? "Weather",
            designJSON: weather?.designJSON ?? "{}",
            updatedAt: .now
        )
    }
}
