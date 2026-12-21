import Foundation
import SharedStore
import SwiftUI
import WidgetCore

struct SillRootScreen: View {
    let library: WidgetLibrary
    let testOptions: SillUITestOptions
    /// A widget id from a placed-widget tap, owned by the app entry point.
    @Binding var pendingWidgetID: String?
    var developerEnvironment: AppEnvironment?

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
        var health: HealthData? = nil
        var web: [String: JSONValue]? = nil
        var calendar: CalendarContextData? = nil
        var state: WidgetInteractionState? = nil
    }

    // B1 is local-only with no account switching, so one device-wide flag
    // is correct here. Scope it by owner when accounts land.
    @AppStorage("sill.hasEverHadWidget") private var hasEverHadWidget = false
    @State private var path: [Route] = []
    @State private var widgets: [SavedWidget] = []
    @State private var problem: String?
    @State private var showingSizes = false
    @State private var showingDeveloper = false
    @State private var showingPaywall = false
    @State private var starter: String?
    @State private var session: SillChatSession?
    @State private var install: Install?
    @State private var returnToLibrary = false
    @State private var failure: String?
    @State private var didLoadLibrary = false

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
                onOpen: { path.append(.detail($0)) },
                onImport: { importWidget(data: $0) },
                onDeveloper: developerEnvironment == nil ? nil : { showingDeveloper = true }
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
            openPendingWidget()
        }
        .onChange(of: pendingWidgetID) { _, _ in
            openPendingWidget()
        }
        .onChange(of: widgets) { _, _ in
            openPendingWidget()
        }
        .onReceive(NotificationCenter.default.publisher(for: .sillWeatherDidRefresh)) { _ in reload() }
        .onReceive(NotificationCenter.default.publisher(for: .sillWebDidRefresh)) { _ in reload() }
        .onReceive(NotificationCenter.default.publisher(for: .sillCalendarDidRefresh)) { _ in reload() }
        .onReceive(NotificationCenter.default.publisher(for: .sillHealthDidRefresh)) { _ in reload() }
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
                health: item.health,
                web: item.web,
                calendar: item.calendar,
                state: item.state
            )
        }
        .sheet(isPresented: $showingDeveloper) {
            if let environment = developerEnvironment {
                DeveloperMenu(environment: environment) {
                    showingDeveloper = false
                    showingPaywall = true
                }
            }
        }
        .sheet(isPresented: $showingPaywall) {
            if let environment = developerEnvironment {
                PaywallScreen(
                    billing: environment.billing,
                    privacyURL: environment.config.privacyPolicyURL,
                    termsURL: environment.config.termsOfServiceURL,
                    onClose: { showingPaywall = false }
                )
            }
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
                let versions = library.versions(id: id)
                SillWidgetDetail(
                    widget: widget,
                    createdAt: versions.last?.createdAt,
                    versions: versions,
                    onEdit: { openEdit(widget, size: $0) },
                    onPreview: { path.append(.libraryPreview(id, $0)) },
                    onGuide: { openGuide(widget, size: $0) },
                    onDelete: { delete(widget) },
                    onDuplicate: { duplicate(widget) },
                    onRename: { rename(widget, to: $0) },
                    onRevert: { revert(widget, to: $0) },
                    onCountdownChange: { setCountdown(widget, target: $0) },
                    onSaveWeather: { saveWeather($0, widget: widget) },
                    onSaveWeb: { saveWeb($0, widget: widget) },
                    onSaveCalendar: { saveCalendar($0, widget: widget) },
                    onSaveReminders: { saveRemindersEnabled($0, widget: widget) },
                    onSaveLocation: { saveLocationEnabled($0, widget: widget) },
                    onSaveContacts: { saveContacts($0, widget: widget) },
                    onSavePhotos: { savePhotos($0, widget: widget) },
                    onSaveMotion: { saveMotionEnabled($0, widget: widget) },
                    onSaveFocus: { saveFocusEnabled($0, widget: widget) },
                    onSaveMusic: { saveMusic($0, widget: widget) },
                    onSaveScreenTime: { saveScreenTimeEnabled($0, widget: widget) },
                    onSaveHome: { saveHomeEnabled($0, widget: widget) },
                    onSaveFeed: { saveFeed($0, widget: widget) },
                    onResetState: { library.resetState(id: widget.id) }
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
                    health: session.widgetID.map { snapshotHealth(id: $0) } ?? nil,
                    web: session.widgetID.map { snapshotWeb(id: $0) } ?? nil,
                    calendar: session.widgetID.map { snapshotCalendar(id: $0) } ?? nil,
                    state: session.widgetID.map { snapshotState(id: $0) } ?? nil
                ) { size in
                    if isDraft {
                        save(session, size: size)
                    } else {
                        install = Install(
                            design: design, size: size, isNew: false, showsSaved: false,
                            weather: session.widgetID.map { snapshotWeather(id: $0) } ?? nil,
                            health: session.widgetID.map { snapshotHealth(id: $0) } ?? nil,
                            web: session.widgetID.map { snapshotWeb(id: $0) } ?? nil,
                            calendar: session.widgetID.map { snapshotCalendar(id: $0) } ?? nil,
                            state: session.widgetID.map { snapshotState(id: $0) } ?? nil
                        )
                    }
                }
            }
        case let .libraryPreview(id, size):
            if let widget = widgets.first(where: { $0.id == id }), let design = decoded(widget) {
                SillPreviewScreen(
                    design: design, initialSize: size, actionTitle: "Add to Home Screen",
                    weather: snapshotWeather(id: widget.id),
                    health: snapshotHealth(id: widget.id),
                    web: snapshotWeb(id: widget.id),
                    calendar: snapshotCalendar(id: widget.id),
                    state: snapshotState(id: widget.id)
                ) {
                    install = Install(
                        design: design, size: $0, isNew: false, showsSaved: false,
                        weather: snapshotWeather(id: widget.id),
                        health: snapshotHealth(id: widget.id),
                        web: snapshotWeb(id: widget.id),
                        calendar: snapshotCalendar(id: widget.id),
                        state: snapshotState(id: widget.id)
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
        didLoadLibrary = true
    }

    /// Consumes a placed-widget tap once the library is loaded. An id that
    /// is not in the library (deleted since placement) is dropped quietly.
    private func openPendingWidget() {
        guard didLoadLibrary, let id = pendingWidgetID else { return }
        pendingWidgetID = nil
        if widgets.contains(where: { $0.id == id }) {
            path = [.detail(id)]
        }
    }

    private func decoded(_ widget: SavedWidget) -> WidgetDesign? {
        try? JSONDecoder().decode(WidgetDesign.self, from: Data(widget.designJSON.utf8))
    }

    private func snapshotWeather(id: String) -> WeatherData? {
        WeatherSnapshotStore(appGroup: library.appGroup)?.read(id: id)?.values?.weatherData
    }

    private func snapshotHealth(id: String) -> HealthData? {
        HealthSnapshotStore(appGroup: library.appGroup)?.read(id: id)?.healthData(at: .now, calendar: .current)
    }

    private func snapshotWeb(id: String) -> [String: JSONValue]? {
        WebSnapshotStore(appGroup: library.appGroup)?.read(id: id)?.values?.widgetCoreFields
    }
    private func snapshotCalendar(id: String) -> CalendarContextData? {
        CalendarSnapshotStore(appGroup: library.appGroup)?.read(id: id)?.contextData
    }

    private func snapshotState(id: String) -> WidgetInteractionState? {
        WidgetStateStore(appGroup: library.appGroup)?.read(id: id)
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
            health: snapshotHealth(id: widget.id),
            web: snapshotWeb(id: widget.id),
            calendar: snapshotCalendar(id: widget.id),
            state: snapshotState(id: widget.id)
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
                health: session.widgetID.map { snapshotHealth(id: $0) } ?? nil,
                web: session.widgetID.map { snapshotWeb(id: $0) } ?? nil,
                calendar: session.widgetID.map { snapshotCalendar(id: $0) } ?? nil,
                state: session.widgetID.map { snapshotState(id: $0) } ?? nil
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

    private func saveWeb(_ binding: WebBinding, widget: SavedWidget) {
        guard var design = decoded(widget) else {
            failure = "This design couldn't be opened."
            return
        }
        let oldBinding = design.bindings?.web
        // Only a URL or mappings change invalidates fetched values; a
        // refresh-minutes-only change keeps the snapshot.
        let needsClear = oldBinding?.url != binding.url
            || oldBinding?.mappings != binding.mappings
        var bindings = design.bindings ?? Bindings()
        bindings.web = binding
        design.bindings = bindings
        do {
            let json = String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
            try library.update(id: widget.id, design: json, note: "Web data")
            if needsClear {
                WebSnapshotStore(appGroup: library.appGroup)?.remove(id: widget.id)
            }
            reload()
        } catch {
            failure = "Your web data couldn't be saved. Try again."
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

    private func saveLocationEnabled(_ enabled: Bool, widget: SavedWidget) {
        guard var design = decoded(widget) else {
            failure = "This design couldn't be opened."
            return
        }
        var bindings = design.bindings ?? Bindings()
        bindings.location = enabled ? LocationBinding() : nil
        design.bindings = bindings
        do {
            let json = String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
            try library.update(id: widget.id, design: json, note: "Location")
            reload()
        } catch {
            failure = "Your location choice couldn't be saved. Try again."
        }
    }

    private func saveContacts(_ binding: ContactsBinding?, widget: SavedWidget) {
        guard var design = decoded(widget) else {
            failure = "This design couldn't be opened."
            return
        }
        var bindings = design.bindings ?? Bindings()
        bindings.contacts = binding
        design.bindings = bindings
        do {
            let json = String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
            try library.update(
                id: widget.id, design: json,
                note: binding == nil ? "Birthdays removed" : "Birthdays")
            reload()
        } catch {
            failure = "Your birthdays choice couldn't be saved. Try again."
        }
    }

    private func savePhotos(_ binding: PhotosBinding?, widget: SavedWidget) {
        guard var design = decoded(widget) else {
            failure = "This design couldn't be opened."
            return
        }
        var bindings = design.bindings ?? Bindings()
        bindings.photos = binding
        design.bindings = bindings
        do {
            let json = String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
            try library.update(
                id: widget.id, design: json,
                note: binding == nil ? "Photo removed" : "Photo")
            reload()
        } catch {
            failure = "Your photo choice couldn't be saved. Try again."
        }
    }

    private func saveMotionEnabled(_ enabled: Bool, widget: SavedWidget) {
        guard var design = decoded(widget) else {
            failure = "This design couldn't be opened."
            return
        }
        var bindings = design.bindings ?? Bindings()
        bindings.motion = enabled ? MotionBinding() : nil
        design.bindings = bindings
        do {
            let json = String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
            try library.update(id: widget.id, design: json, note: "Motion")
            reload()
        } catch {
            failure = "Your motion choice couldn't be saved. Try again."
        }
    }

    private func saveFocusEnabled(_ enabled: Bool, widget: SavedWidget) {
        guard var design = decoded(widget) else {
            failure = "This design couldn't be opened."
            return
        }
        var bindings = design.bindings ?? Bindings()
        bindings.focus = enabled ? FocusBinding() : nil
        design.bindings = bindings
        do {
            let json = String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
            try library.update(id: widget.id, design: json, note: "Focus")
            reload()
        } catch {
            failure = "Your Focus choice couldn't be saved. Try again."
        }
    }

    private func saveScreenTimeEnabled(_ enabled: Bool, widget: SavedWidget) {
        guard var design = decoded(widget) else {
            failure = "This design couldn't be opened."
            return
        }
        var bindings = design.bindings ?? Bindings()
        bindings.screenTime = enabled ? ScreenTimeBinding() : nil
        design.bindings = bindings
        do {
            let json = String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
            try library.update(id: widget.id, design: json, note: "Screen Time")
            reload()
        } catch {
            failure = "Your Screen Time choice couldn't be saved. Try again."
        }
    }

    private func saveHomeEnabled(_ enabled: Bool, widget: SavedWidget) {
        guard var design = decoded(widget) else {
            failure = "This design couldn't be opened."
            return
        }
        var bindings = design.bindings ?? Bindings()
        bindings.home = enabled ? HomeBinding() : nil
        design.bindings = bindings
        do {
            let json = String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
            try library.update(id: widget.id, design: json, note: "Home")
            reload()
        } catch {
            failure = "Your Home choice couldn't be saved. Try again."
        }
    }

    private func saveMusic(_ binding: MusicBinding?, widget: SavedWidget) {
        guard var design = decoded(widget) else {
            failure = "This design couldn't be opened."
            return
        }
        var bindings = design.bindings ?? Bindings()
        bindings.music = binding
        design.bindings = bindings
        do {
            let json = String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
            try library.update(id: widget.id, design: json, note: "Music")
            reload()
        } catch {
            failure = "Your music choice couldn't be saved. Try again."
        }
    }

    private func saveFeed(_ binding: FeedBinding?, widget: SavedWidget) {
        guard var design = decoded(widget) else {
            failure = "This design couldn't be opened."
            return
        }
        var bindings = design.bindings ?? Bindings()
        bindings.feed = binding
        design.bindings = bindings
        do {
            let json = String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
            try library.update(
                id: widget.id, design: json,
                note: binding == nil ? "Feed removed" : "Feed")
            reload()
        } catch {
            failure = "Your feed choice couldn't be saved. Try again."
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

    // MARK: Detail operations

    private func encode(_ design: WidgetDesign) throws -> String {
        String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
    }

    private func duplicate(_ widget: SavedWidget) {
        guard var design = decoded(widget) else {
            failure = "This design couldn't be copied."
            return
        }
        do {
            let name = "\(widget.name) copy"
            design.name = name
            let saved = try library.save(
                design: try encode(design), name: name, chat: widget.chat
            )
            reload()
            path = [.detail(saved.id)]
        } catch {
            failure = "The widget couldn't be copied. Try again."
        }
    }

    private func rename(_ widget: SavedWidget, to name: String) {
        guard var design = decoded(widget) else {
            failure = "This widget couldn't be renamed."
            return
        }
        do {
            design.name = name
            try library.update(
                id: widget.id, design: try encode(design), note: "Renamed", name: name
            )
            reload()
        } catch {
            failure = "The widget couldn't be renamed. Try again."
        }
    }

    private func revert(_ widget: SavedWidget, to versionID: String) {
        let currentDesign = decoded(widget)
        let oldBinding = currentDesign?.bindings?.weather
        let oldHealthBinding = currentDesign?.bindings?.health
        let oldWebBinding = currentDesign?.bindings?.web
        var newBinding: WeatherBinding?
        var newHealthBinding: HealthBinding?
        var newWebBinding: WebBinding?
        if let target = library.versions(id: widget.id).first(where: { $0.id == versionID }),
           let design = try? JSONDecoder().decode(WidgetDesign.self, from: Data(target.designJSON.utf8)) {
            newBinding = design.bindings?.weather
            newHealthBinding = design.bindings?.health
            newWebBinding = design.bindings?.web
        }
        do {
            try library.revert(id: widget.id, to: versionID)
            if oldBinding != newBinding {
                WeatherSnapshotStore(appGroup: library.appGroup)?.remove(id: widget.id)
                library.refreshPublishedPreviews()
            }
            if oldHealthBinding != newHealthBinding {
                HealthSnapshotStore(appGroup: library.appGroup)?.remove(id: widget.id)
                library.refreshPublishedPreviews()
            }
            if oldWebBinding?.url != newWebBinding?.url
                || oldWebBinding?.mappings != newWebBinding?.mappings {
                WebSnapshotStore(appGroup: library.appGroup)?.remove(id: widget.id)
                library.refreshPublishedPreviews()
            }
            reload()
        } catch {
            failure = "The widget couldn't be reverted. Try again."
        }
    }

    private func setCountdown(_ widget: SavedWidget, target: Date) {
        guard var design = decoded(widget), design.bindings?.countdown != nil else {
            failure = "This widget has no countdown to update."
            return
        }
        do {
            let text = ISO8601DateFormatter().string(from: target)
            var bindings = design.bindings ?? Bindings()
            bindings.countdown = CountdownBinding(target: text)
            design.bindings = bindings
            try library.update(
                id: widget.id, design: try encode(design),
                note: "Countdown updated", name: design.name
            )
            reload()
        } catch {
            failure = "The countdown couldn't be updated. Try again."
        }
    }

    private func importWidget(data: Data) {
        guard let design = try? JSONDecoder().decode(WidgetDesign.self, from: data) else {
            failure = "That file isn't a Sill widget design."
            return
        }
        do {
            let name = design.name.isEmpty ? "Imported widget" : design.name
            let saved = try library.save(design: try encode(design), name: name)
            reload()
            path = [.detail(saved.id)]
        } catch {
            failure = "The widget couldn't be imported. Try again."
        }
    }
}
