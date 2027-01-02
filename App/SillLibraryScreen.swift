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
    /// Both states share the same illustration. First launch also explains how to start.
    var isFirstRun: Bool = true
    let onReload: () -> Void
    let onCreate: (String?) -> Void
    let onOpen: (String) -> Void
    var onResume: (SillChatSession) -> Void = { _ in }
    var onDiscard: (SillChatSession) -> Void = { _ in }
    var readingImport = false
    /// True when Files should supply the URL.
    var onStartImport: () -> Bool = { true }
    var onImport: (Result<URL, Error>) -> Void = { _ in }
    var onSettings: () -> Void = {}

    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var designsByID: [String: WidgetDesign] = [:]
    @State private var showingImporter = false
    @State private var showReadActivity = false

    private let suggestions = [
        "A countdown to the weekend",
        "The moon tonight",
        "My next class",
        "My steps today",
    ]

    var body: some View {
        GeometryReader { bounds in
            let margin: CGFloat = bounds.size.width <= 375 ? 16 : 20
            let width = max(0, min(460, bounds.size.width - 2 * margin))
            let headerOverlap: CGFloat = reduceTransparency ? 0 : 16
            let contentPadding: CGFloat = 19
            VStack(spacing: 0) {
                header
                    .frame(width: width)
                    .padding(.top, 7)
                    .zIndex(1)
                ScrollView {
                    VStack(spacing: 18) {
                        if let problem { problemCard(problem) }
                        ForEach(drafts, id: \.draftID) { draft in
                            SillDraftCell(draft: draft, onResume: { onResume(draft) }, onDiscard: { onDiscard(draft) })
                        }
                        if widgets.isEmpty {
                            if drafts.isEmpty && problem == nil {
                                emptyContent.frame(minHeight: max(0, bounds.size.height - 106))
                            }
                        } else {
                            populatedContent(width: width)
                        }
                    }
                    .frame(width: width)
                    .padding(.vertical, contentPadding)
                    .padding(.top, headerOverlap)
                    .frame(maxWidth: .infinity)
                }
                .refreshable { onReload() }
                // Fade to the glow behind the header. The matching inset above
                // keeps the first row fully visible at its original position.
                .mask {
                    VStack(spacing: 0) {
                        LinearGradient(stops: [
                            .init(color: .clear, location: 0),
                            .init(color: .black.opacity(0.04), location: 0.2),
                            .init(color: .black.opacity(0.2), location: 0.4),
                            .init(color: .black.opacity(0.6), location: 0.6),
                            .init(color: .black.opacity(0.94), location: 0.8),
                            .init(color: .black, location: 1)
                        ], startPoint: .top, endPoint: .bottom)
                        .frame(height: headerOverlap + contentPadding)
                        Color.black
                    }
                }
                .padding(.top, -headerOverlap)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            addButton
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background {
                    // A long, eased fade, so tiles dissolve toward the button
                    // with no visible edge.
                    LinearGradient(stops: [
                        .init(color: theme.background.opacity(0), location: 0),
                        .init(color: theme.background.opacity(0.04), location: 0.14),
                        .init(color: theme.background.opacity(0.16), location: 0.28),
                        .init(color: theme.background.opacity(0.38), location: 0.42),
                        .init(color: theme.background.opacity(0.65), location: 0.56),
                        .init(color: theme.background.opacity(0.87), location: 0.70),
                        .init(color: theme.background.opacity(0.97), location: 0.84),
                        .init(color: theme.background, location: 1)
                    ], startPoint: .top, endPoint: .bottom)
                    .padding(.top, -96)
                    .ignoresSafeArea(edges: .bottom)
                    .allowsHitTesting(false)
                }
        }
        .background {
            ZStack {
                theme.background
                SillPearlGlow()
            }
            .ignoresSafeArea()
        }
        .toolbar(.hidden, for: .navigationBar)
        .fileImporter(
            isPresented: $showingImporter,
            allowedContentTypes: [.json, .data]
        ) { result in
            onImport(result)
        }
        .onAppear { rebuildDesigns(widgets) }
        .onChange(of: widgets) { _, newWidgets in
            rebuildDesigns(newWidgets)
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 8) {
            Image("SillLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 62, height: 40)
                .accessibilityHidden(true)
            Text("Sill")
                .font(theme.display(size: 30))
                .tracking(-1.6)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .foregroundStyle(theme.text)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if #available(iOS 26, *), !reduceTransparency {
                // Render both circles together without merging across the gap.
                GlassEffectContainer(spacing: 0) { headerControls }
            } else {
                headerControls
            }
        }
        .frame(minHeight: 44)
    }

    private var headerControls: some View {
        HStack(spacing: 8) {
            SillRoundButton(symbol: "gearshape", label: "Settings") { onSettings() }
                .accessibilityIdentifier("open-settings")
            let busy = readingImport && showReadActivity
            SillRoundButton(
                symbol: busy ? "hourglass" : "square.and.arrow.down",
                label: busy ? "Reading widget file. Choose another file" : "Import a widget"
            ) {
                showingImporter = onStartImport()
            }
            .accessibilityIdentifier("import-widget")
            .preference(key: SillPlanNoticeCovered.self, value: showingImporter)
            .task(id: readingImport) {
                showReadActivity = false
                guard readingImport else { return }
                // Delay only the glyph change. A quick read can finish immediately.
                do { try await Task.sleep(for: .seconds(Motion.Duration.standard)) } catch { return }
                guard !Task.isCancelled else { return }
                showReadActivity = true
            }
        }
    }

    private var addButton: some View {
        SillFloatingAction(action: { onCreate(nil) }) {
            HStack(spacing: 10) {
                Image(systemName: "plus").accessibilityHidden(true)
                Text("Add Widget").fixedSize(horizontal: false, vertical: true)
            }
            .font(theme.body(size: 17).weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(.white)
            .padding(.horizontal, typeSize.isAccessibilitySize ? 16 : 26)
            .padding(.vertical, 10)
            .frame(minWidth: 183, minHeight: 56)
        }
        .accessibilityIdentifier("create-widget")
        .accessibilityHint(addHint)
        .contextMenu {
            if widgets.isEmpty { starterActions }
        }
        .accessibilityActions {
            if widgets.isEmpty { starterActions }
        }
    }

    private var addHint: String {
        guard widgets.isEmpty else { return "Choose a widget size" }
        return isFirstRun
            ? "Choose a size, then describe your widget. Starter ideas are available in Actions."
            : "Starter ideas are available in Actions."
    }

    private var starterActions: some View {
        ForEach(suggestions, id: \.self) { prompt in
            Button(prompt) { onCreate(prompt) }
        }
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
                .accessibilityIdentifier("retry-library")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .contain)
    }

    // MARK: Empty state

    private var emptyContent: some View {
        VStack(spacing: 8) {
            VStack(spacing: 6) {
                emptyTile.frame(width: 90, height: 44)
                HStack(spacing: 8) {
                    emptyTile.frame(width: 42, height: 42)
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(SillTheme().actionFill.gradient)
                        .frame(width: 42, height: 42)
                        .rotationEffect(.degrees(16))
                        .shadow(color: theme.accent.opacity(0.18), radius: 5, y: 3)
                }
            }
            .rotationEffect(.degrees(-7))
            .padding(.bottom, 12)
            .accessibilityHidden(true)
            Text("No saved widgets")
                .font(theme.display(size: 22))
                .foregroundStyle(theme.text)
                .accessibilityAddTraits(.isHeader)
            Text("Widgets you save in chat will appear here.")
                .font(theme.body(size: 16))
                .foregroundStyle(theme.textMuted)
                .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : 178)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var emptyTile: some View {
        RoundedRectangle(cornerRadius: 11, style: .continuous)
            .fill(LinearGradient(colors: [theme.accent.opacity(0.2), theme.accent.opacity(0.06)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(theme.accent.opacity(0.16), lineWidth: 1)
            }
    }

    // MARK: Populated state

    private func populatedContent(width: CGFloat) -> some View {
        VStack(spacing: 16) {
            ForEach(rows, id: \.first.id) { row in
                if let second = row.second {
                    if let third = row.third {
                        SillMixedLibraryLayout(width: width) {
                            widgetCell(row.first)
                            widgetCell(second)
                            widgetCell(third)
                        }
                    } else {
                        HStack(alignment: .top, spacing: 24) {
                            widgetCell(row.first).frame(width: max(0, (width - 24) / 2))
                            widgetCell(second).frame(width: max(0, (width - 24) / 2))
                        }
                    }
                } else {
                    widgetCell(row.first)
                        .frame(maxWidth: displaySize(for: row.first)?.tileWidth ?? .infinity)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private struct LibraryRow {
        let first: SavedWidget
        var second: SavedWidget?
        var third: SavedWidget?
    }

    private var rows: [LibraryRow] {
        var result: [LibraryRow] = []
        var rest = widgets[...]
        while let widget = rest.popFirst() {
            var row = LibraryRow(first: widget)
            if !typeSize.isAccessibilitySize {
                switch displaySize(for: widget) {
                case .small:
                    if let next = rest.firstIndex(where: { displaySize(for: $0) == .small }) {
                        let partner = rest.remove(at: next)
                        // A newly saved small widget can put the XL behind
                        // either square. Keep the trio together in that case.
                        if let index = rest.firstIndex(where: { displaySize(for: $0) == .extraLarge }) {
                            let tall = rest.remove(at: index)
                            row = LibraryRow(first: tall, second: widget, third: partner)
                        } else {
                            row.second = partner
                        }
                    }
                case .extraLarge:
                    if let first = rest.firstIndex(where: { displaySize(for: $0) == .small }),
                       let second = rest[(first + 1)...].firstIndex(where: { displaySize(for: $0) == .small }) {
                        row.third = rest.remove(at: second)
                        row.second = rest.remove(at: first)
                    }
                default:
                    break
                }
            }
            result.append(row)
        }
        return result
    }

    private func widgetCell(_ widget: SavedWidget) -> some View {
        let size = displaySize(for: widget)
        return SavedTileButton(name: widget.name, size: size, open: { onOpen(widget.id) }) {
            if let design = designsByID[widget.id], let size {
                SillWidgetTile(design: design, size: size, weather: WeatherSnapshotStore(appGroup: Bundle.main.appGroupID)?.read(id: widget.id)?.values?.weatherData, health: HealthSnapshotStore(appGroup: Bundle.main.appGroupID)?.read(id: widget.id)?.healthData(at: .now, calendar: .current), web: WebSnapshotStore(appGroup: Bundle.main.appGroupID)?.read(id: widget.id)?.values?.widgetCoreFields, phone: PhoneValues.saved(id: widget.id), state: WidgetStateStore(appGroup: Bundle.main.appGroupID)?.read(id: widget.id), showsChrome: true)
                    .frame(maxWidth: .infinity)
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
        }
        .accessibilityIdentifier("saved-widget")
        .accessibilityLabel(accessibilityLabel(for: widget))
        .accessibilityHint("Opens the widget detail")
    }

    private struct SavedTileButton<Artwork: View>: View {
        let name: String
        let size: WidgetSize?
        let open: () -> Void
        @ViewBuilder let artwork: Artwork
        @State private var activation = false

        var body: some View {
            Button {
                // Only a successful activation changes the trigger. Neither
                // appearance nor an interactive Back can start a new press.
                activation.toggle()
                open()
            } label: {
                artwork
            }
            .buttonStyle(SavedTileStyle(name: name, size: size, activation: activation))
        }
    }

    private struct SavedTileStyle: ButtonStyle {
        let name: String
        let size: WidgetSize?
        let activation: Bool
        @Environment(\.theme) private var theme
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        func makeBody(configuration: Configuration) -> some View {
            let pressed = isEnabled && configuration.isPressed
            let reduced = reduceMotion
            let release = Motion.out(Motion.Duration.exit, reduceMotion: reduced)
            let depth: CGFloat = size == .small ? 0.034 : 0.019
            let cobalt = theme.accent
            let width = size.map { CGFloat($0.referenceWidth) }
            return VStack(spacing: 8) {
                // A quick tap in ScrollView can skip the pressed frame.
                // Carry the same contact into the push without deferring open.
                configuration.label.keyframeAnimator(initialValue: 0.0, trigger: activation) { artwork, carry in
                    let amount = pressed ? 1.0 : carry
                    let scale: CGFloat = reduced ? 1 : 1 - depth * CGFloat(amount)
                    let tone = reduced ? (amount > 0.99 ? Motion.pressOpacity : 1) : 1 - 0.08 * amount
                    artwork
                        .opacity(tone)
                        .scaleEffect(scale, anchor: .trailing)
                        .background {
                            ExposedEdge(scale: scale, referenceWidth: width)
                                .fill(cobalt, style: FillStyle(eoFill: true))
                                .allowsHitTesting(false)
                        }
                        .animation(pressed ? nil : release, value: pressed)
                } keyframes: { _ in
                    MoveKeyframe(1.0)
                    LinearKeyframe(1.0, duration: Motion.Duration.press)
                    CubicKeyframe(0.0, duration: Motion.Duration.exit)
                }
                Text(name)
                    .font(theme.body(size: 14).weight(.medium))
                    .foregroundStyle(theme.textMuted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
    }

    // Cut the scaled artwork out of the plate, even for transparent designs.
    private struct ExposedEdge: Shape {
        var scale: CGFloat
        let referenceWidth: CGFloat?

        var layoutDirectionBehavior: LayoutDirectionBehavior { .mirrors }

        var animatableData: CGFloat {
            get { scale }
            set { scale = newValue }
        }

        func path(in rect: CGRect) -> Path {
            guard scale < 1 else { return Path() }
            let radius = referenceWidth.map { 22 * rect.width / $0 } ?? 22
            let shape = RoundedRectangle(cornerRadius: radius * scale, style: .continuous)
            // Match the compressed face on three sides. Only the leading
            // edge of the card beneath it should peek out.
            let plate = rect.insetBy(dx: 0, dy: rect.height * (1 - scale) / 2)
            var face = plate
            face.size.width *= scale
            face.origin.x = plate.maxX - face.width
            var edge = shape.path(in: plate)
            edge.addPath(shape.path(in: face))
            return edge
        }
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
        return design.layout(for: .large) != nil ? .large : .extraLarge
    }

    static func available(in design: WidgetDesign) -> [WidgetSize] {
        WidgetSize.allCases.filter { design.layout(for: $0) != nil }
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

#Preview("Mixed library with larger text") {
    SillLibraryScreen(
        widgets: SillLibraryPreviewFixtures.mixed,
        problem: nil, onReload: {}, onCreate: { _ in }, onOpen: { _ in }
    )
    .environment(\.dynamicTypeSize, .xxxLarge)
}

#Preview("Size picker") {
    SillSizePicker(onContinue: { _ in })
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
            onResetState: {},
            onSaveCode: { _ in }
        )
    }
}

private enum SillLibraryPreviewFixtures {
    // Regression order: the medium must stay below the XL and both smalls.
    static var mixed: [SavedWidget] {
        guard let sample = ExampleLibrary.design(kind: .mountTam) else { return [] }
        let entries: [(WidgetSize, String)] = [
            (.small, "Early morning forecast on the trail"),
            (.medium, "Weekend weather at the summit"),
            (.extraLarge, "Mount Tam sunrise and trail conditions"),
            (.small, "Weather at home"),
        ]
        return entries.compactMap { size, name in
            var design = sample
            guard let layout = sample.layouts[size == .extraLarge ? .large : size] else { return nil }
            design.layouts = [size: layout]
            guard let data = try? JSONEncoder().encode(design) else { return nil }
            return SavedWidget(id: name, name: name, designJSON: String(decoding: data, as: UTF8.self), updatedAt: .now)
        }
    }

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
