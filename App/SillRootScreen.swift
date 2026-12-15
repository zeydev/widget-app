import Foundation
import SharedStore
import SwiftUI
import WidgetCore

struct SillRootScreen: View {
    let library: WidgetLibrary
    let testOptions: SillUITestOptions

    private enum Route: Hashable {
        case detail(String)
        case chat
        case draftPreview
        case libraryPreview(String, WidgetSize)
    }

    private struct Install: Identifiable {
        var id: UUID = UUID()
        let design: WidgetDesign
        let size: WidgetSize
        let isNew: Bool
        let showsSaved: Bool
        var weather: WeatherData? = nil
        var calendar: CalendarContextData? = nil
    }

    // B1 is local-only with no account switching, so one device-wide flag
    // is correct here. Scope it by owner when accounts land.
    @AppStorage("sill.hasEverHadWidget") private var hasEverHadWidget = false
    @State private var path: [Route] = []
    @State private var widgets: [SavedWidget] = []
    @State private var problem: String?
    @State private var showingSizes = false
    @State private var starter: String?
    @State private var session: SillChatSession?
    @State private var install: Install?
    @State private var returnToLibrary = false
    @State private var failure: String?

    var body: some View {
        NavigationStack(path: $path) {
            SillLibraryScreen(
                widgets: widgets,
                problem: problem,
                isFirstRun: !hasEverHadWidget,
                onReload: reload,
                onCreate: {
                    starter = $0
                    showingSizes = true
                },
                onOpen: { path.append(.detail($0)) }
            )
            .navigationDestination(for: Route.self) { route in
                // Chat hides the system bar behind its custom header. Applying
                // visible here would override that and stack a system back
                // button above the custom one, so only force it elsewhere.
                if case .chat = route {
                    destination(route)
                } else {
                    destination(route).toolbar(.visible, for: .navigationBar)
                }
            }
        }
        .task {
            reload()
            library.publish()
        }
        .onReceive(NotificationCenter.default.publisher(for: .sillWeatherDidRefresh)) { _ in reload() }
        .onReceive(NotificationCenter.default.publisher(for: .sillCalendarDidRefresh)) { _ in reload() }
        .onChange(of: path) { _, newPath in
            if !newPath.contains(.chat) {
                session?.stop()
                session = nil
            }
        }
        .sheet(isPresented: $showingSizes) {
            SillSizePicker { choice in
                showingSizes = false
                session = SillChatSession(choice: choice, prompt: starter, testOptions: testOptions)
                path.append(.chat)
            }
        }
        .sheet(item: $install, onDismiss: finishInstall) { item in
            SillInstallSheet(
                design: item.design,
                size: item.size,
                isNew: item.isNew,
                showsSaved: item.showsSaved,
                weather: item.weather,
                calendar: item.calendar
            )
        }
        .alert("Something went wrong", isPresented: Binding(
            get: { failure != nil },
            set: { if !$0 { failure = nil } }
        )) {
            Button("OK", role: .cancel) { failure = nil }
        } message: {
            Text(failure ?? "")
        }
    }

    @ViewBuilder
    private func destination(_ route: Route) -> some View {
        switch route {
        case let .detail(id):
            if let widget = widgets.first(where: { $0.id == id }) {
                SillWidgetDetail(
                    widget: widget,
                    createdAt: library.versions(id: id).last?.createdAt,
                    onEdit: { openEdit(widget, size: $0) },
                    onPreview: { path.append(.libraryPreview(id, $0)) },
                    onGuide: { openGuide(widget, size: $0) },
                    onDelete: { delete(widget) },
                    onSaveWeather: { saveWeather($0, widget: widget) },
                    onSaveCalendar: { saveCalendar($0, widget: widget) },
                    onSaveReminders: { saveRemindersEnabled($0, widget: widget) }
                )
            } else {
                ContentUnavailableView("Widget unavailable", systemImage: "square.stack")
            }
        case .chat:
            if let session {
                SillChatScreen(
                    session: session,
                    onPreview: { path.append(.draftPreview) },
                    onSave: { save(session, size: session.size) }
                )
            }
        case .draftPreview:
            if let session, let design = session.design {
                let isDraft = session.hasChanges || !session.isEditing
                SillPreviewScreen(
                    design: design, initialSize: session.size,
                    actionTitle: isDraft ? "Save widget" : "Add to Home Screen",
                    actionEnabled: isDraft ? session.canSave : !session.isGenerating,
                    weather: session.widgetID.map { snapshotWeather(id: $0) } ?? nil,
                    calendar: session.widgetID.map { snapshotCalendar(id: $0) } ?? nil
                ) { size in
                    if isDraft {
                        save(session, size: size)
                    } else {
                        install = Install(
                            design: design, size: size, isNew: false, showsSaved: false,
                            weather: session.widgetID.map { snapshotWeather(id: $0) } ?? nil,
                            calendar: session.widgetID.map { snapshotCalendar(id: $0) } ?? nil
                        )
                    }
                }
            }
        case let .libraryPreview(id, size):
            if let widget = widgets.first(where: { $0.id == id }), let design = decoded(widget) {
                SillPreviewScreen(
                    design: design, initialSize: size, actionTitle: "Add to Home Screen",
                    weather: snapshotWeather(id: widget.id),
                    calendar: snapshotCalendar(id: widget.id)
                ) {
                    install = Install(
                        design: design, size: $0, isNew: false, showsSaved: false,
                        weather: snapshotWeather(id: widget.id),
                        calendar: snapshotCalendar(id: widget.id)
                    )
                }
            }
        }
    }

    private func reload() {
        do {
            widgets = try library.savedWidgets()
            if !widgets.isEmpty { hasEverHadWidget = true }
            problem = nil
        } catch {
            problem = "Your widgets couldn't be loaded. Try again."
        }
    }

    private func decoded(_ widget: SavedWidget) -> WidgetDesign? {
        try? JSONDecoder().decode(WidgetDesign.self, from: Data(widget.designJSON.utf8))
    }

    private func snapshotWeather(id: String) -> WeatherData? {
        WeatherSnapshotStore(appGroup: library.appGroup)?.read(id: id)?.values?.weatherData
    }

    private func snapshotCalendar(id: String) -> CalendarContextData? {
        CalendarSnapshotStore(appGroup: library.appGroup)?.read(id: id)?.contextData
    }

    private func openEdit(_ widget: SavedWidget, size: WidgetSize) {
        guard let design = decoded(widget) else {
            failure = "This design couldn't be opened for editing."
            return
        }
        session = SillChatSession(widget: widget, design: design, size: size, testOptions: testOptions)
        path.append(.chat)
    }

    private func openGuide(_ widget: SavedWidget, size: WidgetSize) {
        guard let design = decoded(widget) else {
            failure = "This design couldn't be opened."
            return
        }
        install = Install(
            design: design, size: size, isNew: false, showsSaved: false,
            weather: snapshotWeather(id: widget.id),
            calendar: snapshotCalendar(id: widget.id)
        )
    }

    private func save(_ session: SillChatSession, size: WidgetSize) {
        guard install == nil, session.canSave, let design = session.design else { return }
        do {
            let json = String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
            if let id = session.widgetID {
                try library.update(
                    id: id, design: json, note: "Edited in chat",
                    name: design.name, chat: session.completedTurns
                )
            } else {
                try library.save(design: json, name: design.name, chat: session.completedTurns)
            }
            reload()
            returnToLibrary = true
            install = Install(
                design: design, size: size, isNew: !session.isEditing, showsSaved: true,
                weather: session.widgetID.map { snapshotWeather(id: $0) } ?? nil,
                calendar: session.widgetID.map { snapshotCalendar(id: $0) } ?? nil
            )
        } catch {
            failure = "Your widget couldn't be saved. Your draft is still open."
        }
    }

    private func finishInstall() {
        guard returnToLibrary else { return }
        returnToLibrary = false
        if let id = session?.widgetID {
            path = [.detail(id)]
        } else {
            path = []
        }
    }

    private func saveWeather(_ binding: WeatherBinding, widget: SavedWidget) {
        guard var design = decoded(widget) else {
            failure = "This design couldn't be opened."
            return
        }
        let oldBinding = design.bindings?.weather
        var bindings = design.bindings ?? Bindings()
        bindings.weather = binding
        design.bindings = bindings
        if oldBinding != binding {
            WeatherSnapshotStore(appGroup: library.appGroup)?.remove(id: widget.id)
        }
        do {
            let json = String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
            try library.update(id: widget.id, design: json, note: "Weather place")
            reload()
        } catch {
            failure = "Your weather place couldn't be saved. Try again."
        }
    }

    private func saveCalendar(_ binding: CalendarBinding?, widget: SavedWidget) {
        guard var design = decoded(widget) else {
            failure = "This design couldn't be opened."
            return
        }
        var bindings = design.bindings ?? Bindings()
        bindings.calendar = binding
        design.bindings = bindings
        do {
            let json = String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
            try library.update(
                id: widget.id, design: json,
                note: binding == nil ? "Calendar removed" : "Calendar")
            reload()
        } catch {
            failure = "Your calendar choice couldn't be saved. Try again."
        }
    }

    private func saveRemindersEnabled(_ enabled: Bool, widget: SavedWidget) {
        guard var design = decoded(widget) else {
            failure = "This design couldn't be opened."
            return
        }
        var bindings = design.bindings ?? Bindings()
        bindings.reminders = enabled ? RemindersBinding() : nil
        design.bindings = bindings
        do {
            let json = String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
            try library.update(id: widget.id, design: json, note: "Reminders list")
            reload()
        } catch {
            failure = "Your reminders choice couldn't be saved. Try again."
        }
    }

    private func delete(_ widget: SavedWidget) {
        do {
            try library.deletePermanently(id: widget.id)
            path.removeAll()
            reload()
        } catch {
            failure = "The widget couldn't be deleted. Try again."
        }
    }
}
