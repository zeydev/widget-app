import DesignKit
import Foundation
import SharedStore
import SwiftUI
import UniformTypeIdentifiers
import WidgetCore

// B1 library. The size picker and widget detail live in their own files.
// These views own layout only. The parent owns navigation, loading, and every
// persistence call, and passes results in through the closures below.

// MARK: - Library

struct SillLibraryScreen: View {
    let widgets: [SavedWidget]
    /// Chats left before saving.
    var drafts: [SillChatSession] = []
    let problem: String?
    /// Changes when new live values are stored. The tiles read them from disk.
    var valuesVersion = 0
    /// True only before the first widget is ever saved. After the last
    /// widget is deleted the empty library shows its own copy instead.
    var isFirstRun: Bool = true
    let onReload: () -> Void
    let onCreate: (String?) -> Void
    let onOpen: (String) -> Void
    var onResume: (SillChatSession) -> Void = { _ in }
    var onDiscard: (SillChatSession) -> Void = { _ in }
    /// Receives the raw bytes of a picked `.json` file. The parent validates
    /// and saves; this view only reads the file.
    var onImport: (Data) -> Void = { _ in }
    var onSettings: () -> Void = {}

    @Environment(\.theme) private var theme
    @State private var designsByID: [String: WidgetDesign] = [:]
    @State private var sampleDesign: WidgetDesign?
    @State private var showingImporter = false

    private let suggestions = [
        "A countdown to the weekend",
        "The moon tonight",
        "My next class",
        "My steps today",
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                if let problem {
                    problemCard(problem)
                        .padding(.top, 16)
                }
                if !drafts.isEmpty {
                    VStack(alignment: .leading, spacing: 28) {
                        ForEach(drafts, id: \.draftID) { draft in
                            SillDraftCell(draft: draft, onResume: { onResume(draft) }, onDiscard: { onDiscard(draft) })
                        }
                    }
                    .padding(.top, 20)
                }
                if widgets.isEmpty {
                    emptyContent
                } else {
                    populatedContent
                        .padding(.top, drafts.isEmpty ? 20 : 28)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(theme.background.ignoresSafeArea())
        // Keeps scrolled widgets from running under the clock.
        .safeAreaInset(edge: .top, spacing: 0) {
            Color.clear.frame(height: 0).background(theme.background)
        }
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
        .fileImporter(
            isPresented: $showingImporter,
            allowedContentTypes: [.json, .data]
        ) { result in
            if case let .success(url) = result {
                let scoped = url.startAccessingSecurityScopedResource()
                let data = try? Data(contentsOf: url)
                if scoped { url.stopAccessingSecurityScopedResource() }
                if let data { onImport(data) }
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
        // The plus button sits in line with the "Widgets" title, top
        // aligned, instead of on its own row above it.
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Widgets")
                    .font(theme.display(size: 34))
                    .foregroundStyle(theme.text)
                    .accessibilityAddTraits(.isHeader)
                if !widgets.isEmpty {
                    Text("\(widgets.count) saved")
                        .font(theme.body(size: 15))
                        .foregroundStyle(theme.textMuted)
                }
            }
            Spacer(minLength: 0)
            SillRoundButton(symbol: "gearshape", label: "Settings") { onSettings() }
                .accessibilityIdentifier("open-settings")
            SillRoundButton(symbol: "square.and.arrow.down", label: "Import a widget") {
                showingImporter = true
            }
            .accessibilityIdentifier("import-widget")
            SillRoundButton(symbol: "plus", label: "Create a widget", tinted: true) { onCreate(nil) }
                .accessibilityIdentifier(widgets.isEmpty ? "create-widget-top-empty" : "create-widget")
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
            Text(isFirstRun ? "No widgets yet" : "Your library is empty")
                .font(theme.body(size: 17))
                .fontWeight(.semibold)
                .foregroundStyle(theme.text)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 22)
            Text(isFirstRun
                 ? "Describe one in a sentence. Sill builds it while you watch."
                 : "Make a new widget, or start from one of these.")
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

    /// Small-only widgets pair up. Medium and large widgets, and any
    /// design that does not decode, take a full width row on their own.
    private var rows: [LibraryRow] {
        var result: [LibraryRow] = []
        var rest = widgets[...]
        while let widget = rest.popFirst() {
            guard displaySize(for: widget) == .small else {
                result.append(.full(widget))
                continue
            }
            // The next small one moves up to fill the row.
            let partner = rest.firstIndex { displaySize(for: $0) == .small }
            result.append(.pair(widget, partner.map { rest.remove(at: $0) }))
        }
        return result
    }

    @ViewBuilder
    private func widgetCell(_ widget: SavedWidget) -> some View {
        Button { onOpen(widget.id) } label: {
            VStack(alignment: .leading, spacing: 8) {
                if let design = designsByID[widget.id], let size = displaySize(for: widget) {
                    SillWidgetTile(design: design, size: size, weather: WeatherSnapshotStore(appGroup: Bundle.main.appGroupID)?.read(id: widget.id)?.values?.weatherData, health: HealthSnapshotStore(appGroup: Bundle.main.appGroupID)?.read(id: widget.id)?.healthData(at: .now, calendar: .current), web: WebSnapshotStore(appGroup: Bundle.main.appGroupID)?.read(id: widget.id)?.values?.widgetCoreFields, phone: PhoneValues.saved(id: widget.id), state: WidgetStateStore(appGroup: Bundle.main.appGroupID)?.read(id: widget.id), showsChrome: true)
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
                        .overlay {
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .stroke(theme.rule, lineWidth: 0.5)
                        }
                        .shadow(color: .black.opacity(0.10), radius: 12, x: 0, y: 5)
                        .aspectRatio(2.14, contentMode: .fit)
                }
                // 6pt optical inset: flush with the card edge the caption
                // text stem sits inside the corner curve on wide widgets,
                // which read as misaligned against the card. Hairline
                // tracking keeps the column aligned with the card edge.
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
                .padding(.leading, 6)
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
            ExampleLibrary.design(kind: .mountTam)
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

enum SillWidgetSizes {
    static func preferred(in design: WidgetDesign) -> WidgetSize {
        if design.layout(for: .medium) != nil { return .medium }
        if design.layout(for: .small) != nil { return .small }
        return WidgetSize.allCases.last { design.layout(for: $0) != nil && !$0.isLockScreen }
            ?? WidgetSize.lockScreen.first { design.layout(for: $0) != nil } ?? .large
    }

    /// What a size picker offers. The two Lock Screen shapes are always shown
    /// together, so they count as one.
    static func available(in design: WidgetDesign) -> [WidgetSize] {
        let shape = WidgetSize.lockScreen.first { design.layout(for: $0) != nil }
        return WidgetSize.home.filter { design.layout(for: $0) != nil } + (shape.map { [$0] } ?? [])
    }

    static func pickerTitle(_ size: WidgetSize) -> String {
        size.isLockScreen ? "Lock Screen" : size.title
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
    SillSizePicker(onContinue: { _, _ in })
}

#Preview("Widget detail") {
    NavigationStack {
        SillWidgetDetail(
            widget: SillLibraryPreviewFixtures.weatherWidget,
            createdAt: .now,
            versions: [],
            onEdit: { _ in },
            onPreview: { _ in },
            onGuide: { _ in },
            onLockScreen: {},
            onDelete: {},
            onDuplicate: {},
            onRename: { _ in },
            onRevert: { _ in },
            onCountdownChange: { _ in },
            onSaveWeather: { _ in },
            onSaveWeb: { _ in },
            onSaveCalendar: { _ in },
            onSaveReminders: { _ in },
            onSaveLocation: { _ in },
            onSaveContacts: { _ in },
            onSavePhotos: { _ in },
            onSaveMotion: { _ in },
            onSaveFocus: { _ in },
            onSaveMusic: { _ in },
            onSaveHome: { _ in },
            onSaveFeed: { _ in },
            onResetState: {}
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
