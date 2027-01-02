import DataKit
import DesignKit
import Foundation
import SharedStore
import SwiftUI
import UIKit
import UXKit
import WidgetCore

// MARK: - Widget detail

/// One editable web mapping row (an alias and the JSON path it reads).
/// A struct rather than a tuple so SwiftUI bindings reach its fields and
/// ForEach keeps row identity when a row is removed.
private struct WebMappingRow: Identifiable {
    var id = UUID()
    var alias = ""
    var path = ""
}

struct SillWidgetDetail: View {
    struct ImportReceipt {
        let id: String
        let name: String
        let conflictingName: String?
        var presented: Bool?
    }

    let widget: SavedWidget
    var receipt: ImportReceipt? = nil
    let createdAt: Date?
    /// Newest first, as `WidgetLibrary.versions(id:)` returns them.
    let versions: [WidgetVersion]
    let onEdit: (WidgetSize) -> Void
    let onPreview: (WidgetSize) -> Void
    let onGuide: (WidgetSize) -> Void
    let onDelete: () -> Void
    let onDuplicate: () -> Void
    let onRename: (String) -> Void
    let onRevert: (String) -> Void
    let onCountdownChange: (Date) -> Void
    let onSaveWeather: (WeatherBinding) -> Void
    let onSaveWeb: (WebBinding) -> Void
    let onSaveCalendar: (CalendarBinding?) -> Void
    let onSaveReminders: (Bool) -> Void
    let onSaveLocation: (Bool) -> Void
    let onSaveContacts: (ContactsBinding?) -> Void
    let onSavePhotos: (PhotosBinding?) -> Void
    let onSaveMotion: (Bool) -> Void
    let onSaveFocus: (Bool) -> Void
    let onSaveMusic: (MusicBinding?) -> Void
    let onSaveHome: (Bool) -> Void
    let onSaveFeed: (FeedBinding?) -> Void
    let onResetState: () -> Void
    let onSaveCode: (WidgetDesign) throws -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.theme) private var theme
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var design: WidgetDesign?
    @State private var hasLoadedDesign = false
    @State private var importDeadline: ContinuousClock.Instant?
    @State private var importFinished = false
    @State private var importLayout: ImportReceipt?
    @State private var selectedSize: WidgetSize?
    @State private var showDeleteConfirmation = false
    @State private var showRenameAlert = false
    @State private var showCode = false
    @State private var renameDraft = ""
    @State private var showCountdownEditor = false
    @State private var countdownDraft = Date.now
    @State private var revertTargetID: String?
    @State private var showRevertConfirmation = false
    @State private var placeText = ""
    @State private var unitsIsImperial = false
    @State private var weatherSnapshot: WidgetWeatherSnapshot?
    @State private var widgetState: WidgetInteractionState?
    @State private var healthSnapshot: WidgetHealthSnapshot?
    @State private var healthStatuses: [HealthPermissionMetric: PermissionAuthorization] = [:]
    @State private var isSavingWeather = false
    @State private var weatherSaveError: String?
    @State private var seededWidgetID: String?
    @State private var webSnapshot: WidgetWebSnapshot?
    @State private var webURLText = ""
    @State private var showsWebDetails = false
    @State private var webRefreshMinutes = 30
    @State private var webRefreshUpperBound = 10080
    @State private var webMappingRows: [WebMappingRow] = []
    @State private var isSavingWeb = false
    @State private var isTestingWeb = false
    @State private var webSaveError: String?
    @State private var webTestResult: String?
    @State private var webTestFailed = false
    @State private var seededWebBinding: WebBinding?
    @State private var calendarAuth: PermissionAuthorization = .notDetermined
    @State private var remindersAuth: PermissionAuthorization = .notDetermined
    @State private var calendarSnapshot: WidgetCalendarSnapshot?
    @State private var selectedCalendarID: String?
    @State private var lookaheadDays = 7
    @State private var calendars: [(id: String, title: String)] = []
    @State private var showCalendarPrimer = false
    @State private var showRemindersPrimer = false
    @State private var showLocationPrimer = false
    @State private var showContactsPrimer = false
    @State private var locationAuth: PermissionAuthorization = .notDetermined
    @State private var contactsAuth: PermissionAuthorization = .notDetermined
    @State private var locationSnapshot: WidgetLocationSnapshot?
    @State private var contactsSnapshot: WidgetContactsSnapshot?
    @State private var contactsAllEnabled = true
    @State private var selectedContactIDs: Set<String> = []
    @State private var contactsLimit = 10
    @State private var birthdayContacts: [(id: String, name: String)] = []
    @State private var seededContactsWidgetID: String?
    @State private var missingBoundCalendar = false
    @State private var showPhotosPrimer = false
    @State private var photosAuth: PermissionAuthorization = .notDetermined
    @State private var photoSnapshot: WidgetPhotoSnapshot?
    @State private var photoMode = "random"
    @State private var seededPhotosWidgetID: String?
    @State private var motionSnapshot: WidgetMotionSnapshot?
    @State private var showFocusPrimer = false
    @State private var focusAuth: PermissionAuthorization = .notDetermined
    @State private var focusSnapshot: WidgetFocusSnapshot?
    @State private var showMusicPrimer = false
    @State private var musicAuth: PermissionAuthorization = .notDetermined
    @State private var musicSnapshot: WidgetMusicSnapshot?
    @State private var musicMode = "recent"
    @State private var seededMusicWidgetID: String?
    @State private var showHomePrimer = false
    @State private var homeAuth: PermissionAuthorization = .notDetermined
    @State private var homeSnapshot: WidgetHomeSnapshot?
    @State private var feedData: WidgetFeedData?
    @State private var feedMappingRows: [WebMappingRow] = []
    @State private var seededFeedWidgetID: String?
    @State private var feedSaveError: String?

    private var weatherBinding: WeatherBinding? {
        design?.bindings?.weather
    }

    private var calendarBinding: CalendarBinding? {
        design?.bindings?.calendar
    }

    private var remindersBinding: RemindersBinding? {
        design?.bindings?.reminders
    }

    private var locationBinding: LocationBinding? {
        design?.bindings?.location
    }

    private var contactsBinding: ContactsBinding? {
        design?.bindings?.contacts
    }

    private var photosBinding: PhotosBinding? {
        design?.bindings?.photos
    }

    private var motionBinding: MotionBinding? {
        design?.bindings?.motion
    }

    private var focusBinding: FocusBinding? {
        design?.bindings?.focus
    }

    private var musicBinding: MusicBinding? {
        design?.bindings?.music
    }

    private var homeBinding: HomeBinding? {
        design?.bindings?.home
    }

    private var feedBinding: FeedBinding? {
        design?.bindings?.feed
    }

    // ponytail: literal "weather." text in the design JSON is a false positive here; acceptable because it only shows the weather card for a widget that mentions weather.
    private var showsWeatherSettings: Bool {
        weatherBinding != nil || widget.designJSON.contains("weather.")
    }

    // ponytail: literal "calendar."/"reminders." text in the design JSON is a false positive here; acceptable because it only shows the calendar card for a widget that mentions calendar or reminders.
    private var showsCalendarSettings: Bool {
        calendarBinding != nil || remindersBinding != nil
            || widget.designJSON.contains("calendar.")
            || widget.designJSON.contains("reminders.")
    }

    private var healthBinding: HealthBinding? {
        design?.bindings?.health
    }

    // ponytail: literal "health." text in the design JSON is a false positive here; acceptable because it only shows the health row for a widget that mentions health.
    private var showsHealthSettings: Bool {
        healthBinding != nil || widget.designJSON.contains("health.")
    }

    private var webBinding: WebBinding? {
        design?.bindings?.web
    }

    // ponytail: literal "location." text in the design JSON is a false positive here;
    // acceptable because it only shows the location card for a widget that mentions location.
    private var showsLocationSettings: Bool {
        locationBinding != nil || widget.designJSON.contains("location.")
    }

    // ponytail: literal "contacts." text in the design JSON is a false positive here;
    // acceptable because it only shows the contacts card for a widget that mentions contacts.
    private var showsContactsSettings: Bool {
        contactsBinding != nil || widget.designJSON.contains("contacts.")
    }

    // ponytail: literal "photos." text in the design JSON is a false positive here;
    // acceptable because it only shows the photos card for a widget that mentions photos.
    private var showsPhotosSettings: Bool {
        photosBinding != nil || widget.designJSON.contains("photos.")
    }

    // ponytail: literal "motion." text in the design JSON is a false positive here;
    // acceptable because it only shows the motion card for a widget that mentions motion.
    private var showsMotionSettings: Bool {
        motionBinding != nil || widget.designJSON.contains("motion.")
    }

    // ponytail: literal "focus." text in the design JSON is a false positive here;
    // acceptable because it only shows the Focus card for a widget that mentions focus.
    private var showsFocusSettings: Bool {
        focusBinding != nil || widget.designJSON.contains("focus.")
    }

    // ponytail: literal "music." text in the design JSON is a false positive here;
    // acceptable because it only shows the music card for a widget that mentions music.
    private var showsMusicSettings: Bool {
        musicBinding != nil || widget.designJSON.contains("music.")
    }

    // ponytail: literal "home." text in the design JSON is a false positive here;
    // acceptable because it only shows the Home card for a widget that mentions it.
    private var showsHomeSettings: Bool {
        homeBinding != nil || widget.designJSON.contains("home.")
    }

    // ponytail: literal "feed." text in the design JSON is a false positive here;
    // acceptable because it only shows the feed card for a widget that mentions feed.
    private var showsFeedSettings: Bool {
        feedBinding != nil || widget.designJSON.contains("feed.")
    }

    // ponytail: literal "web." text in the design JSON is a false positive here; acceptable because it only shows the web card for a widget that mentions web.
    private var showsWebSettings: Bool {
        webBinding != nil || widget.designJSON.contains("web.")
    }

    /// The binding's metrics as UXKit primer metrics, mapped by rawValue.
    private var bindingMetricSet: Set<HealthPermissionMetric> {
        Set((healthBinding?.metrics ?? []).compactMap {
            HealthPermissionMetric(rawValue: $0.rawValue)
        })
    }

    /// Binding metric names in binding order, lower-case as written.
    private var healthMetricNames: [String] {
        (healthBinding?.metrics ?? []).map(\.rawValue)
    }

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

    private var activeImport: ImportReceipt? {
        guard let receipt, receipt.id == widget.id, receipt.name == widget.name,
              receipt.presented != false, !hasLoadedDesign || design?.layout(for: size) != nil else { return nil }
        return receipt
    }

    // The root can clear the receipt while the detail is still sliding away.
    // Keep its typesetting for this visit, never its permission to announce.
    private var headingImport: ImportReceipt? {
        if let activeImport { return activeImport }
        guard let importLayout, importLayout.id == widget.id, importLayout.name == widget.name else { return nil }
        return importLayout
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if availableSizes.count > 1 {
                    sizePicker
                        .padding(.bottom, 16)
                }
                preview
                SillAccessCard(bindings: design?.bindings) {
                    reloadPermissionStatuses()
                    reloadDesign()
                }
                .padding(.top, 20)
                actions
                    .padding(.top, 12)
                Text("Placed widgets update when you save a change.")
                    .font(theme.body(size: 13))
                    .foregroundStyle(theme.textMuted)
                    .padding(.top, 10)
                if countdownTarget != nil {
                    countdownCard
                        .padding(.top, 16)
                }
                metaCard
                    .padding(.top, 16)
                if showsWeatherSettings {
                    weatherCard
                        .padding(.top, 16)
                }
                if showsWebSettings {
                    webCard
                        .padding(.top, 16)
                }
                if showsCalendarSettings {
                    calendarCard
                        .padding(.top, 16)
                }
                if showsLocationSettings {
                    locationCard
                        .padding(.top, 16)
                }
                if showsContactsSettings {
                    contactsCard
                        .padding(.top, 16)
                }
                if showsPhotosSettings {
                    photosCard
                        .padding(.top, 16)
                }
                if showsMotionSettings {
                    motionCard
                        .padding(.top, 16)
                }
                if showsFocusSettings {
                    focusCard
                        .padding(.top, 16)
                }
                if showsMusicSettings {
                    musicCard
                        .padding(.top, 16)
                }
                if showsHomeSettings {
                    homeCard
                        .padding(.top, 16)
                }
                if showsFeedSettings {
                    feedCard
                        .padding(.top, 16)
                }
                // Minimal #54 surface; generalized settings sheet is #50.
                if design?.bindings?.countdown != nil {
                    WidgetNotificationSettings(widgetID: widget.id, widgetName: widget.name, designJSON: widget.designJSON)
                        .padding(.top, 16)
                }
                if versions.count > 1 {
                    historyCard
                        .padding(.top, 16)
                }
                deleteRow
                    .padding(.top, 20)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if let headingImport {
                importHeading(headingImport)
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .background(theme.background)
            }
        }
        .background(theme.background)
        .navigationTitle(headingImport == nil ? widget.name : "")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { if receipt != nil { importFinished = true } }
        .onAppear { reloadDesign() }
        .onReceive(SillRootScreen.valuesDidChange) { _ in reloadDesign() }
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
        .sheet(isPresented: $showCode) {
            if let design {
                SillCodeSheet(design: design, initialSize: size, onSave: onSaveCode)
            }
        }
        .sheet(isPresented: $showCalendarPrimer) {
            PermissionPrimer(kind: .calendar) { result in
                showCalendarPrimer = false
                reloadPermissionStatuses()
                if result == .authorized {
                    // Load and seed the picker only. Nothing is bound until
                    // the user picks a calendar and taps Save.
                    loadCalendars()
                }
            }
        }
        .sheet(isPresented: $showRemindersPrimer) {
            PermissionPrimer(kind: .reminders) { result in
                showRemindersPrimer = false
                reloadPermissionStatuses()
                if result == .authorized {
                    onSaveReminders(true)
                }
            }
        }
        .sheet(isPresented: $showLocationPrimer) {
            PermissionPrimer(kind: .location) { result in
                showLocationPrimer = false
                reloadPermissionStatuses()
                if result == .authorized {
                    onSaveLocation(true)
                }
            }
        }
        .sheet(isPresented: $showContactsPrimer) {
            PermissionPrimer(kind: .contacts) { result in
                showContactsPrimer = false
                reloadPermissionStatuses()
                if result == .authorized {
                    loadBirthdayContacts()
                }
            }
        }
        .sheet(isPresented: $showFocusPrimer) {
            PermissionPrimer(kind: .focus) { result in
                showFocusPrimer = false
                reloadPermissionStatuses()
                if result == .authorized {
                    onSaveFocus(true)
                }
            }
        }
        .sheet(isPresented: $showMusicPrimer) {
            PermissionPrimer(kind: .music) { result in
                showMusicPrimer = false
                reloadPermissionStatuses()
                if result == .authorized {
                    onSaveMusic(MusicBinding(mode: musicMode))
                }
            }
        }
        .sheet(isPresented: $showHomePrimer) {
            PermissionPrimer(kind: .home) { result in
                showHomePrimer = false
                reloadPermissionStatuses()
                if result == .authorized {
                    onSaveHome(true)
                }
            }
        }
        .sheet(isPresented: $showPhotosPrimer) {
            PermissionPrimer(kind: .photos) { result in
                showPhotosPrimer = false
                reloadPermissionStatuses()
                if result == .authorized || result == .limited {
                    onSavePhotos(PhotosBinding(mode: photoMode))
                }
            }
        }
    }

    private var revertVersion: WidgetVersion? {
        guard let revertTargetID else { return nil }
        return versions.first(where: { $0.id == revertTargetID })
    }

    private var countdownTarget: Date? {
        guard let design, let text = design.bindings?.countdown?.target else { return nil }
        return parseISODate(text, timeZone: .current)
    }

    // Travel with the design, clear of both the outgoing wordmark and Back.
    // This is the only name before, during and after the confirmation.
    private func importHeading(_ layout: ImportReceipt) -> some View {
        let presented = activeImport?.presented == true
        let announcing = presented && !importFinished
        let confirmation = layout.conflictingName == nil ? "Imported \(widget.name)" : "Imported a copy, \(widget.name)"
        let plainID = presented ? "imported-widget-title" : "widget-detail-heading"
        let name = HStack(spacing: 4) {
            if let requested = layout.conflictingName {
                // Only freeName's appended number is a suffix. Keep it visible
                // and let stack spacing replace its leading space in either direction.
                Text(verbatim: requested).truncationMode(.middle)
                Text(verbatim: String(widget.name.dropFirst(requested.count + 1)))
                    .fixedSize()
            } else {
                Text(verbatim: widget.name).truncationMode(.middle)
            }
        }
        .font(.headline)
        .foregroundStyle(theme.text)
        .lineLimit(1)
        // Keep the name on the artwork's leading edge throughout the push.
        // Drop the qualifier text before shortening the name for the check.
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                name
                importQualifier(layout, announcing: announcing, showText: true)
            }
            .fixedSize()
            HStack(spacing: 8) {
                name
                importQualifier(layout, announcing: announcing, showText: false)
                    .fixedSize()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(announcing ? confirmation : widget.name)
        .accessibilityIdentifier(announcing ? "import-receipt" : plainID)
        .accessibilityAddTraits(.isHeader)
        .task(id: presented) {
            // Start once the native push has landed. A cancelled task may resume
            // on this visit, but it must keep the original reading deadline.
            guard presented, !importFinished else { return }
            importLayout = layout
            let clock = ContinuousClock()
            let deadline = importDeadline ?? clock.now.advanced(by: .seconds(3))
            if importDeadline == nil { importDeadline = deadline }
            do { try await clock.sleep(until: deadline) } catch { return }
            importFinished = true
        }
    }

    private func importQualifier(_ receipt: ImportReceipt, announcing: Bool, showText: Bool) -> some View {
        HStack(spacing: 3) {
            Image(systemName: "checkmark.circle.fill")
            if showText {
                Text(receipt.conflictingName == nil ? "Imported" : "Imported a copy")
            }
        }
        .font(.footnote.weight(.semibold))
        .lineLimit(1)
        .foregroundStyle(theme.positive)
        .opacity(announcing ? 1 : 0)
        .animation(Motion.out(Motion.Duration.fast, reduceMotion: reduceMotion), value: importFinished)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: Preview

    // Lay out the destination once. The tile and the rows below it follow
    // the same presentation height, even when a tap reverses the resize.
    private struct PreviewSpace: ViewModifier, Animatable {
        var height: CGFloat
        let targetHeight: CGFloat
        let maxScale: CGFloat

        var animatableData: CGFloat {
            get { height }
            set { height = newValue }
        }

        func body(content: Content) -> some View {
            let scale = targetHeight > 0 ? min(height / targetHeight, maxScale) : 1
            content
                .fixedSize(horizontal: false, vertical: true)
                .scaleEffect(scale, anchor: .top)
                .frame(height: targetHeight > 0 ? targetHeight * scale : nil, alignment: .top)
                // Height is already interpolated. Apply each sample directly
                // so the scale can't lag behind the space reserved for it.
                .transaction { transaction in
                    if targetHeight > 0 { transaction.animation = nil }
                }
        }
    }

    private struct PreviewResize: ViewModifier {
        let size: WidgetSize
        let interactive: Bool
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
        @State private var width: CGFloat = 0

        func body(content: Content) -> some View {
            // Keep live controls and accessibility focus at their final bounds.
            let instant = reduceMotion || voiceOver || interactive
            let tileWidth = min(width, size.tileWidth)
            let height = instant ? 0 : tileWidth * CGFloat(size.referenceHeight / size.referenceWidth)
            // Only Small and Large share a near-square shape. Switch other
            // layouts directly so a wide tile never has to fill a tall frame.
            let shapeGroup = size == .large ? WidgetSize.small : size
            content
                .transaction(value: size) { $0.animation = nil }
                .modifier(PreviewSpace(
                    height: height,
                    targetHeight: height,
                    maxScale: tileWidth > 0 ? width / tileWidth : 1
                ))
                .transaction(value: shapeGroup) { $0.animation = nil }
                .animation(Motion.out(Motion.Duration.standard, reduceMotion: instant), value: size)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        }
    }

    @ViewBuilder
    private var preview: some View {
        if let design, design.layout(for: size) != nil {
            let interactive = design.containsButton
            SillWidgetTile(design: design, size: size, weather: weatherSnapshot?.values?.weatherData, health: healthSnapshot?.healthData(at: .now, calendar: .current), web: webSnapshot?.values?.widgetCoreFields, phone: PhoneValues.saved(id: widget.id), designID: widget.id, state: widgetState)
                .frame(maxWidth: size.tileWidth)
                .frame(maxWidth: .infinity, alignment: .center)
                .modifier(PreviewResize(size: size, interactive: interactive))
                .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
                .accessibilityElement(children: interactive ? .contain : .ignore)
                .accessibilityLabel("\(widget.name) preview, \(size.title)")
                // The buttons work here too, and the placed widget follows.
                .onReceive(NotificationCenter.default.publisher(for: .sillWidgetStateDidChange)) { note in
                    guard note.object as? String == widget.id else { return }
                    widgetState = WidgetStateStore(appGroup: Bundle.main.appGroupID)?.read(id: widget.id)
                }
        } else if hasLoadedDesign {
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
            set: { selectedSize = $0 }
        )
    }

    // MARK: Actions

    private var actions: some View {
        VStack(spacing: 0) {
            actionRow(
                symbol: "bubble.left",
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
            if design?.containsButton == true {
                divider
                actionRow(
                    symbol: "arrow.counterclockwise",
                    title: "Reset widget state",
                    identifier: "reset-widget-state"
                ) {
                    onResetState()
                    widgetState = WidgetStateStore(appGroup: Bundle.main.appGroupID)?.read(id: widget.id)
                }
            }
            divider
            actionRow(
                symbol: "pencil",
                title: "Rename",
                identifier: "rename-widget"
            ) {
                renameDraft = widget.name
                showRenameAlert = true
            }
            divider
            actionRow(
                symbol: "doc.on.doc",
                title: "Duplicate",
                identifier: "duplicate-widget"
            ) { onDuplicate() }
        }
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(theme.rule, lineWidth: 1)
        }
        .alert("Rename widget", isPresented: $showRenameAlert) {
            TextField("Name", text: $renameDraft)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                let name = renameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty { onRename(String(name.prefix(60))) }
            }
            .disabled(renameDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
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

    // MARK: Countdown editor

    private var countdownCard: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text("Countdown target")
                    .font(theme.body(size: 16))
                    .foregroundStyle(theme.text)
                Spacer(minLength: 8)
                if let countdownTarget {
                    Text("\(monthDay(countdownTarget)), \(time(countdownTarget))")
                        .font(theme.body(size: 16))
                        .foregroundStyle(theme.textMuted)
                        .multilineTextAlignment(.trailing)
                }
                Button("Edit") {
                    if let countdownTarget { countdownDraft = countdownTarget }
                    showCountdownEditor = true
                }
                .font(theme.body(size: 16).weight(.semibold))
                .foregroundStyle(theme.accent)
                .frame(minHeight: 44)
                .accessibilityIdentifier("edit-countdown")
            }
            .padding(.horizontal, 16)
        }
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(theme.rule, lineWidth: 1)
        }
        .sheet(isPresented: $showCountdownEditor) {
            countdownEditor
        }
    }

    private var countdownEditor: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Countdown target")
                .font(theme.display(size: 22))
                .foregroundStyle(theme.text)
                .accessibilityAddTraits(.isHeader)
            DatePicker(
                "Countdown target",
                selection: $countdownDraft,
                displayedComponents: [.date, .hourAndMinute]
            )
            .labelsHidden()
            .frame(maxWidth: .infinity, alignment: .center)
            HStack(spacing: 12) {
                Button("Cancel") { showCountdownEditor = false }
                    .font(theme.body(size: 16).weight(.semibold))
                    .foregroundStyle(theme.textMuted)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(theme.surface, in: Capsule())
                    .accessibilityIdentifier("cancel-countdown")
                Button("Save") {
                    showCountdownEditor = false
                    onCountdownChange(countdownDraft)
                }
                .font(theme.body(size: 16).weight(.semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(theme.accent, in: Capsule())
                .accessibilityIdentifier("save-countdown")
            }
        }
        .padding(20)
        .frame(maxWidth: 480)
        .frame(maxWidth: .infinity)
        .background(theme.background)
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }

    // MARK: History

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("History")
                .font(theme.body(size: 15).weight(.semibold))
                .foregroundStyle(theme.textMuted)
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 6)
                .accessibilityIdentifier("widget-history")
            ForEach(Array(versions.prefix(20)), id: \.id) { version in
                if version.id != versions.first?.id { divider }
                historyRow(version)
            }
            if versions.count > 20 {
                Text("Showing the 20 most recent versions.")
                    .font(theme.body(size: 13))
                    .foregroundStyle(theme.textMuted)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
            } else {
                Color.clear.frame(height: 8)
            }
        }
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(theme.rule, lineWidth: 1)
        }
        .alert("Revert to this version?", isPresented: $showRevertConfirmation) {
            Button("Cancel", role: .cancel) { revertTargetID = nil }
            Button("Revert") {
                if let revertTargetID { onRevert(revertTargetID) }
                revertTargetID = nil
            }
            .accessibilityIdentifier("confirm-revert-version")
        } message: {
            if let version = revertVersion {
                Text(
                    "The design will go back to \"\(version.note)\" from \(dayTime(version.createdAt)). "
                        + "The current version stays in history, so this can be undone."
                )
            }
        }
    }

    private func historyRow(_ version: WidgetVersion) -> some View {
        // Only the newest matching version is "Current"; older identical
        // designs (after a revert) keep their Revert button.
        let isCurrent = version.id
            == versions.first(where: { $0.designJSON == widget.designJSON })?.id
        return HStack(spacing: 12) {
            if let past = try? JSONDecoder().decode(
                WidgetDesign.self, from: Data(version.designJSON.utf8)
            ) {
                SillWidgetTile(design: past, size: SillWidgetSizes.preferred(in: past))
                    .frame(width: 54)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(version.note)
                    .font(theme.body(size: 16).weight(.semibold))
                    .foregroundStyle(theme.text)
                    .lineLimit(1)
                Text(dayTime(version.createdAt))
                    .font(theme.body(size: 13))
                    .foregroundStyle(theme.textMuted)
            }
            Spacer(minLength: 8)
            if isCurrent {
                Text("Current")
                    .font(theme.body(size: 15))
                    .foregroundStyle(theme.textMuted)
                    .accessibilityIdentifier("current-version")
            } else {
                Button("Revert") {
                    revertTargetID = version.id
                    showRevertConfirmation = true
                }
                .font(theme.body(size: 15).weight(.semibold))
                .foregroundStyle(theme.accent)
                .frame(minHeight: 44)
                .accessibilityLabel("Revert to \(version.note)")
                .accessibilityIdentifier("revert-\(version.id)")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .accessibilityElement(children: .contain)
    }

    // MARK: Meta and delete

    private var metaCard: some View {
        VStack(spacing: 0) {
            metaRow(title: "Created", value: createdText)
            divider
            metaRow(title: "Last edited", value: lastEditedText)
            if showsWeatherSettings {
                divider
                metaRow(title: "Weather data", value: weatherFreshnessText)
            }
            if showsHealthSettings {
                divider
                metaRow(title: "Health data", value: healthFreshnessText)
            }
            if showsWebSettings {
                divider
                metaRow(title: "Web data", value: webFreshnessText)
            }
            if showsCalendarSettings {
                divider
                metaRow(title: "Calendar data", value: calendarFreshnessText)
            }
            if design?.pen != nil {
                divider
                codeRow
            }
        }
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(theme.rule, lineWidth: 1)
        }
    }

    private var weatherCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Weather")
                .font(theme.body(size: 16).weight(.semibold))
                .foregroundStyle(theme.text)
            Text(design?.bindings?.weather?.followsLocation == true
                ? "This widget shows the weather where you are. The place below is used when your location is not available. Coordinates are sent to Open-Meteo to fetch conditions."
                : "Pick a place to show its weather. The place and its coordinates are sent to Open-Meteo to fetch conditions, and saved with this widget. Your location is not used.")
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
            TextField("Place", text: $placeText)
                .font(theme.body(size: 16))
                .textFieldStyle(.roundedBorder)
                .disabled(isSavingWeather)
                .accessibilityIdentifier("weather-place")
            Picker("Units", selection: $unitsIsImperial) {
                Text("Metric").tag(false)
                Text("Imperial").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .disabled(isSavingWeather)
            .accessibilityIdentifier("weather-units")
            if let weatherSaveError {
                Text(weatherSaveError)
                    .font(theme.body(size: 13))
                    .foregroundStyle(theme.danger)
            }
            HStack {
                Spacer()
                Button("Save place") { saveWeather() }
                    .font(theme.body(size: 16))
                    .foregroundStyle(theme.accent)
                    .disabled(
                        placeText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || isSavingWeather
                    )
                    .accessibilityIdentifier("save-weather-place")
                if isSavingWeather {
                    ProgressView()
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(theme.rule, lineWidth: 1)
        }
    }

    /// The mappings the rows currently describe, trimmed. A row where
    /// both fields are still empty is left out; any other row is included
    /// as typed, so validation can name the bad alias or path.
    private var webCandidateMappings: [String: String] {
        var mappings: [String: String] = [:]
        for row in webMappingRows {
            let alias = row.alias.trimmingCharacters(in: .whitespacesAndNewlines)
            let path = row.path.trimmingCharacters(in: .whitespacesAndNewlines)
            if alias.isEmpty, path.isEmpty { continue }
            mappings[alias] = path
        }
        return mappings
    }

    /// True when two rows carry the same trimmed, non-empty alias. The
    /// candidate dictionary would silently collapse the duplicate, so
    /// the rows themselves are compared.
    private var hasDuplicateWebAliases: Bool {
        let aliases = webMappingRows
            .map { $0.alias.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return Set(aliases).count != aliases.count
    }

    /// The shared rules' verdict on the current fields, for display and
    /// for disabling Save and Test fetch. The decoder enforces the same
    /// shared messages. Two form-only gates follow, in the same path so
    /// the card shows one message: duplicate row aliases, then a host
    /// shape the address policy rejects (a private or local literal;
    /// a DNS name passes here and its resolution is checked at fetch).
    private var webValidationError: String? {
        let url = webURLText.trimmingCharacters(in: .whitespacesAndNewlines)
        if let message = WebBindingRules.validationError(
            url: url,
            mappings: webCandidateMappings,
            refreshMinutes: webRefreshMinutes
        ) {
            return message
        }
        if hasDuplicateWebAliases {
            return "Each alias can appear only once."
        }
        if let host = URL(string: url)?.host, !host.isEmpty,
           let rejection = WebAddressPolicy.hostRejection(host) {
            return rejection
        }
        return nil
    }

    private var webCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Web data")
                .font(theme.body(size: 16).weight(.semibold))
                .foregroundStyle(theme.text)
            Text(webSummary)
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
            DisclosureGroup(isExpanded: $showsWebDetails) {
                webDetails.padding(.top, 12)
            } label: {
                Text("Advanced")
                    .font(theme.body(size: 16))
                    .foregroundStyle(theme.text)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
            .tint(theme.accent)
            .accessibilityIdentifier("web-advanced")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(theme.rule, lineWidth: 1)
        }
    }

    private var webSummary: String {
        let kept = "If a refresh fails, the last values stay on the widget."
        guard let url = webBinding.flatMap({ URL(string: $0.url) }), let host = url.host else { return kept }
        // Keys never go through iCloud, so this device needs its own.
        if LinkSecrets.needsReconnect(url.absoluteString) {
            return url.path.contains("source/")
                ? "To see live values on this device, open Settings, then Connected apps, and connect the app here too. Then edit this widget in chat and ask for the data again."
                : "To see live values on this device, open Advanced and enter the address again. Its key stayed on the device where you added it."
        }
        // A /source/ link is Sill's own server reading the real sources.
        return url.path.contains("/source/")
            ? "Sill keeps the live values up to date for you. \(kept)"
            : "Live values come from \(host). \(kept)"
    }

    /// The raw address and field mappings, for people who want to change them.
    private var webDetails: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Sill reads this HTTPS address and the JSON fields below. No sign-in or token is sent.")
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
            TextField("URL", text: $webURLText)
                .font(theme.body(size: 16))
                .textFieldStyle(.roundedBorder)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .disabled(isSavingWeb || isTestingWeb)
                .accessibilityIdentifier("web-url")
            Stepper("Refresh every \(webRefreshMinutes) minutes", value: $webRefreshMinutes, in: 15...webRefreshUpperBound, step: 15)
                .font(theme.body(size: 16))
                .foregroundStyle(theme.text)
                .disabled(isSavingWeb || isTestingWeb)
                .accessibilityIdentifier("web-refresh")
            ForEach($webMappingRows) { $row in
                let rowID = $row.wrappedValue.id
                HStack(spacing: 8) {
                    TextField("Alias", text: $row.alias)
                        .font(theme.body(size: 16))
                        .textFieldStyle(.roundedBorder)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .disabled(isSavingWeb || isTestingWeb)
                    TextField("JSON path", text: $row.path)
                        .font(theme.body(size: 16))
                        .textFieldStyle(.roundedBorder)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .disabled(isSavingWeb || isTestingWeb)
                    Button {
                        webMappingRows.removeAll { $0.id == rowID }
                    } label: {
                        Image(systemName: "minus.circle")
                            .font(theme.body(size: 17))
                            .foregroundStyle(theme.danger)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(isSavingWeb || isTestingWeb || webMappingRows.count <= 1)
                    .accessibilityLabel("Remove mapping")
                }
            }
            Button("Add mapping") {
                webMappingRows.append(WebMappingRow())
            }
            .font(theme.body(size: 16))
            .foregroundStyle(theme.accent)
            .disabled(isSavingWeb || isTestingWeb || webMappingRows.count >= 16)
            .accessibilityIdentifier("add-web-mapping")
            if let webValidationError {
                Text(webValidationError)
                    .font(theme.body(size: 13))
                    .foregroundStyle(theme.danger)
            }
            if let webSaveError {
                Text(webSaveError)
                    .font(theme.body(size: 13))
                    .foregroundStyle(theme.danger)
            }
            if let webTestResult {
                Text(webTestResult)
                    .font(theme.body(size: 13))
                    .foregroundStyle(webTestFailed ? theme.danger : theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 12) {
                Button("Test fetch") { runWebTest() }
                    .font(theme.body(size: 16))
                    .foregroundStyle(theme.accent)
                    .disabled(isSavingWeb || isTestingWeb || webValidationError != nil)
                    .accessibilityIdentifier("web-test-fetch")
                Spacer(minLength: 8)
                if isTestingWeb || isSavingWeb {
                    ProgressView()
                }
                Button("Save web data") { saveWeb() }
                    .font(theme.body(size: 16))
                    .foregroundStyle(theme.accent)
                    .disabled(isSavingWeb || isTestingWeb || webValidationError != nil)
                    .accessibilityIdentifier("save-web-data")
            }
        }
    }

    private var calendarCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Calendar")
                .font(theme.body(size: 16).weight(.semibold))
                .foregroundStyle(theme.text)
            Text("Events stay on this device in the app group snapshot. Pick one calendar here, or read them all.")
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
            calendarPermissionArea
            if calendarBinding != nil {
                Button("Remove calendar from widget") { onSaveCalendar(nil) }
                    .font(theme.body(size: 16))
                    .foregroundStyle(theme.danger)
                    .accessibilityIdentifier("remove-calendar")
            }
            Toggle("Reminders list", isOn: remindersToggleBinding)
                .accessibilityIdentifier("calendar-reminders-toggle")
            if remindersAuth == .denied || remindersAuth == .limited {
                Text("Reminders access is off. Turn it on in Settings to show open reminders in this widget.")
                    .font(theme.body(size: 13))
                    .foregroundStyle(theme.textMuted)
                Button("Open Settings") { openAppSettings() }
                    .font(theme.body(size: 16))
                    .foregroundStyle(theme.accent)
                    .accessibilityIdentifier("open-settings-reminders")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(theme.rule, lineWidth: 1)
        }
    }

    @ViewBuilder
    private var calendarPermissionArea: some View {
        switch calendarAuth {
        case .notDetermined:
            Button("Enable calendar access") { showCalendarPrimer = true }
                .font(theme.body(size: 16))
                .foregroundStyle(theme.accent)
                .accessibilityIdentifier("enable-calendar-access")
        case .denied, .limited:
            Text("Calendar access is off. Turn it on in Settings to show events in this widget.")
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
            Button("Open Settings") { openAppSettings() }
                .font(theme.body(size: 16))
                .foregroundStyle(theme.accent)
                .accessibilityIdentifier("open-settings-calendar")
        case .authorized:
            if calendars.isEmpty {
                Text("No calendars found")
                    .font(theme.body(size: 15))
                    .foregroundStyle(theme.textMuted)
            } else {
                Picker("Calendar", selection: $selectedCalendarID) {
                    ForEach(calendars.indices, id: \.self) { index in
                        Text(calendars[index].title).tag(calendars[index].id as String?)
                    }
                }
                .accessibilityIdentifier("calendar-picker")
                if missingBoundCalendar {
                    Text("This calendar is no longer available. Pick another one above.")
                        .font(theme.body(size: 13))
                        .foregroundStyle(theme.textMuted)
                }
                Stepper("Days ahead: \(lookaheadDays)", value: $lookaheadDays, in: 1...30)
                    .accessibilityIdentifier("calendar-lookahead")
                HStack {
                    Spacer()
                    Button("Save calendar") {
                        guard let selectedCalendarID else { return }
                        onSaveCalendar(CalendarBinding(
                            calendarID: selectedCalendarID, lookaheadDays: lookaheadDays))
                    }
                    .font(theme.body(size: 16))
                    .foregroundStyle(theme.accent)
                    .disabled(selectedCalendarID == nil)
                    .accessibilityIdentifier("save-calendar")
                }
            }
        }
    }

    private var remindersToggleBinding: Binding<Bool> {
        Binding(
            get: { remindersBinding != nil },
            set: { newValue in handleRemindersToggle(newValue) }
        )
    }

    private func handleRemindersToggle(_ enabled: Bool) {
        guard enabled else {
            onSaveReminders(false)
            return
        }
        switch remindersAuth {
        case .authorized:
            onSaveReminders(true)
        case .notDetermined:
            showRemindersPrimer = true
        case .denied, .limited:
            break
        }
    }

    private func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    private func loadCalendars() {
        var list = [(id: "all", title: "All calendars")] + EKCalendarDataClient.listCalendars()
        missingBoundCalendar = false
        if let boundID = calendarBinding?.calendarID, EKCalendarDataClient.readsEveryCalendar(boundID) {
            selectedCalendarID = "all"
        } else if let boundID = calendarBinding?.calendarID,
           !list.contains(where: { $0.id == boundID }) {
            // The bound calendar is gone (deleted or no longer shared).
            // Show a synthetic row so the selection stays visible instead
            // of silently keeping a stale ID behind a blank picker.
            missingBoundCalendar = true
            list.append((id: boundID, title: "Missing calendar"))
        }
        calendars = list
        if selectedCalendarID == nil {
            selectedCalendarID = calendars.first?.id
        }
    }

    private func reloadPermissionStatuses() {
        Task { @MainActor in
            let calendarStatus = await PermissionCenter.status(for: .calendar)
            if calendarStatus == .authorized {
                loadCalendars()
            }
            calendarAuth = calendarStatus
            remindersAuth = await PermissionCenter.status(for: .reminders)
            locationAuth = await PermissionCenter.status(for: .location)
            contactsAuth = await PermissionCenter.status(for: .contacts)
            photosAuth = await PermissionCenter.status(for: .photos)
            focusAuth = await PermissionCenter.status(for: .focus)
            musicAuth = await PermissionCenter.status(for: .music)
            homeAuth = await PermissionCenter.status(for: .home)
            if contactsAuth == .authorized {
                loadBirthdayContacts()
            }
        }
    }

// MARK: Location card

    private var locationCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Location")
                .font(theme.body(size: 16).weight(.semibold))
                .foregroundStyle(theme.text)
            Text("Your location is used only for this widget. Apple looks up the place name. Weather that follows you sends your approximate location to Open-Meteo.")
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
            locationPermissionArea
            if locationBinding != nil {
                Button("Remove location from widget") { onSaveLocation(false) }
                    .font(theme.body(size: 16))
                    .foregroundStyle(theme.danger)
                    .accessibilityIdentifier("remove-location")
            }
            if let snap = locationSnapshot, snap.values != nil {
                Text(locationFreshnessText)
                    .font(theme.body(size: 13))
                    .foregroundStyle(theme.textMuted)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(theme.rule, lineWidth: 1)
        }
        .accessibilityIdentifier("location-card")
    }

    @ViewBuilder
    private var locationPermissionArea: some View {
        switch locationAuth {
        case .notDetermined:
            Button("Enable location access") { showLocationPrimer = true }
                .font(theme.body(size: 16))
                .foregroundStyle(theme.accent)
                .accessibilityIdentifier("enable-location-access")
        case .denied:
            Text("Location access is off. Turn it on in Settings to show your current place in this widget.")
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
            Button("Open Settings") { openAppSettings() }
                .font(theme.body(size: 16))
                .foregroundStyle(theme.accent)
                .accessibilityIdentifier("open-settings-location")
        case .authorized, .limited:
            Text("Location access is on.")
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
        }
    }

    private var locationFreshnessText: String {
        guard let snap = locationSnapshot else { return "Not fetched yet" }
        switch snap.freshness(at: .now) {
        case .fresh:
            return "Updated \(dayTime(snap.fetchedAt ?? .now)) \u{00B7} CoreLocation"
        case .stale:
            if !snap.lastAttemptSucceeded, let last = snap.lastAttemptAt {
                return "Stale \u{00B7} last try failed \(time(last))"
            }
            if let fetched = snap.fetchedAt {
                return "Stale \u{00B7} updated \(dayTime(fetched))"
            }
            return "Stale"
        case .none:
            if !snap.lastAttemptSucceeded, let last = snap.lastAttemptAt {
                return "Not fetched \u{00B7} failed \(time(last))"
            }
            return "Not fetched yet"
        }
    }

    // MARK: Contacts card

    private var contactsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Birthdays")
                .font(theme.body(size: 16).weight(.semibold))
                .foregroundStyle(theme.text)
            Text("Upcoming birthdays from your contacts, read on this device. Only the contacts you pick here are shown.")
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
            contactsPermissionArea
            if contactsBinding != nil {
                Button("Remove birthdays from widget") { onSaveContacts(nil) }
                    .font(theme.body(size: 16))
                    .foregroundStyle(theme.danger)
                    .accessibilityIdentifier("remove-contacts")
            }
            if contactsSnapshot != nil {
                Text(contactsFreshnessText)
                    .font(theme.body(size: 13))
                    .foregroundStyle(theme.textMuted)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(theme.rule, lineWidth: 1)
        }
        .accessibilityIdentifier("contacts-card")
    }

    @ViewBuilder
    private var contactsPermissionArea: some View {
        switch contactsAuth {
        case .notDetermined:
            Button("Enable contacts access") { showContactsPrimer = true }
                .font(theme.body(size: 16))
                .foregroundStyle(theme.accent)
                .accessibilityIdentifier("enable-contacts-access")
        case .denied:
            Text("Contacts access is off. Turn it on in Settings to show birthdays in this widget.")
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
            Button("Open Settings") { openAppSettings() }
                .font(theme.body(size: 16))
                .foregroundStyle(theme.accent)
                .accessibilityIdentifier("open-settings-contacts")
        case .authorized, .limited:
            Toggle("All upcoming birthdays", isOn: $contactsAllEnabled)
                .accessibilityIdentifier("contacts-all-toggle")
            if !contactsAllEnabled {
                if birthdayContacts.isEmpty {
                    Text("No contacts with birthdays found")
                        .font(theme.body(size: 15))
                        .foregroundStyle(theme.textMuted)
                } else {
                    ForEach(birthdayContacts, id: \.id) { contact in
                        Toggle(contact.name, isOn: contactToggleBinding(id: contact.id))
                    }
                }
            }
            Stepper("Show: \(contactsLimit)", value: $contactsLimit, in: 1...50)
                .accessibilityIdentifier("contacts-limit")
            HStack {
                Spacer()
                Button("Save birthdays") {
                    onSaveContacts(ContactsBinding(
                        contactIDs: contactsAllEnabled ? [] : Array(selectedContactIDs).sorted(),
                        limit: contactsLimit))
                }
                .font(theme.body(size: 16))
                .foregroundStyle(theme.accent)
                .accessibilityIdentifier("save-contacts")
            }
        }
    }

    private func contactToggleBinding(id: String) -> Binding<Bool> {
        Binding(
            get: { selectedContactIDs.contains(id) },
            set: { newValue in
                if newValue {
                    selectedContactIDs.insert(id)
                } else {
                    selectedContactIDs.remove(id)
                }
            }
        )
    }

    private var contactsFreshnessText: String {
        guard let snap = contactsSnapshot else { return "Not fetched yet" }
        switch snap.freshness(at: .now) {
        case .fresh:
            return "Updated \(dayTime(snap.fetchedAt ?? .now)) \u{00B7} Contacts"
        case .stale:
            if !snap.lastAttemptSucceeded, let last = snap.lastAttemptAt {
                return "Stale \u{00B7} last try failed \(time(last))"
            }
            if let fetched = snap.fetchedAt {
                return "Stale \u{00B7} updated \(dayTime(fetched))"
            }
            return "Stale"
        case .none:
            if !snap.lastAttemptSucceeded, let last = snap.lastAttemptAt {
                return "Not fetched \u{00B7} failed \(time(last))"
            }
            return "Not fetched yet"
        }
    }

    private func loadBirthdayContacts() {
        birthdayContacts = ContactsDataClient.listContactsWithBirthdays()
    }

    // MARK: Photos card

    private var photosCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Photo")
                .font(theme.body(size: 16).weight(.semibold))
                .foregroundStyle(theme.text)
            Text("A photo from your library, picked on this device. The widget shows a downsampled copy it rotates on each refresh.")
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
            photosPermissionArea
            if photosBinding != nil {
                Button("Remove photo from widget") { onSavePhotos(nil) }
                    .font(theme.body(size: 16))
                    .foregroundStyle(theme.danger)
                    .accessibilityIdentifier("remove-photos")
            }
            if photoSnapshot?.values?.assetID != nil {
                Text(photosFreshnessText)
                    .font(theme.body(size: 13))
                    .foregroundStyle(theme.textMuted)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(theme.rule, lineWidth: 1)
        }
        .accessibilityIdentifier("photos-card")
    }

    @ViewBuilder
    private var photosPermissionArea: some View {
        switch photosAuth {
        case .notDetermined:
            Button("Enable photo access") { showPhotosPrimer = true }
                .font(theme.body(size: 16))
                .foregroundStyle(theme.accent)
                .accessibilityIdentifier("enable-photos-access")
        case .denied:
            Text("Photo access is off. Turn it on in Settings to show a library photo in this widget.")
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
            Button("Open Settings") { openAppSettings() }
                .font(theme.body(size: 16))
                .foregroundStyle(theme.accent)
                .accessibilityIdentifier("open-settings-photos")
        case .authorized, .limited:
            Picker("Photo source", selection: $photoMode) {
                Text("Random photo").tag("random")
                Text("Most recent").tag("recent")
                Text("On this day").tag("onThisDay")
                Text("Favourite").tag("favourite")
            }
            .accessibilityIdentifier("photos-mode")
            HStack {
                Spacer()
                Button("Save photo") {
                    onSavePhotos(PhotosBinding(mode: photoMode))
                }
                .font(theme.body(size: 16))
                .foregroundStyle(theme.accent)
                .accessibilityIdentifier("save-photos")
            }
        }
    }

    private var photosFreshnessText: String {
        guard let snap = photoSnapshot else { return "Not fetched yet" }
        switch snap.freshness(at: .now) {
        case .fresh:
            return "Updated \(dayTime(snap.fetchedAt ?? .now)) \u{00B7} Photos"
        case .stale:
            if !snap.lastAttemptSucceeded, let last = snap.lastAttemptAt {
                return "Stale \u{00B7} last try failed \(time(last))"
            }
            if let fetched = snap.fetchedAt {
                return "Stale \u{00B7} updated \(dayTime(fetched))"
            }
            return "Stale"
        case .none:
            if !snap.lastAttemptSucceeded, let last = snap.lastAttemptAt {
                return "Not fetched \u{00B7} failed \(time(last))"
            }
            return "Not fetched yet"
        }
    }

    // MARK: Motion card

    private var motionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Motion")
                .font(theme.body(size: 16).weight(.semibold))
                .foregroundStyle(theme.text)
            Text("Today's steps, floors, distance and current activity from the motion coprocessor, read on this device. No prompt is needed: the system only reads while this widget is on.")
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
            if motionBinding != nil {
                Button("Remove motion from widget") { onSaveMotion(false) }
                    .font(theme.body(size: 16))
                    .foregroundStyle(theme.danger)
                    .accessibilityIdentifier("remove-motion")
            } else {
                Button("Show motion in widget") { onSaveMotion(true) }
                    .font(theme.body(size: 16))
                    .foregroundStyle(theme.accent)
                    .accessibilityIdentifier("save-motion")
            }
            if motionSnapshot?.values?.hasAnyMetric == true {
                Text(motionFreshnessText)
                    .font(theme.body(size: 13))
                    .foregroundStyle(theme.textMuted)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(theme.rule, lineWidth: 1)
        }
        .accessibilityIdentifier("motion-card")
    }

    // MARK: Focus card

    private var focusCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Focus")
                .font(theme.body(size: 16).weight(.semibold))
                .foregroundStyle(theme.text)
            Text("Whether a Focus is on, read on this device. Sill sees only on or off, not which Focus.")
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
            focusPermissionArea
            if focusBinding != nil {
                Button("Remove Focus from widget") { onSaveFocus(false) }
                    .font(theme.body(size: 16))
                    .foregroundStyle(theme.danger)
                    .accessibilityIdentifier("remove-focus")
            } else if focusAuth == .authorized {
                Button("Show Focus in widget") { onSaveFocus(true) }
                    .font(theme.body(size: 16))
                    .foregroundStyle(theme.accent)
                    .accessibilityIdentifier("save-focus")
            }
            if let fetched = focusSnapshot?.fetchedAt {
                Text("Updated \(dayTime(fetched))")
                    .font(theme.body(size: 13))
                    .foregroundStyle(theme.textMuted)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(theme.rule, lineWidth: 1)
        }
        .accessibilityIdentifier("focus-card")
    }

    @ViewBuilder
    private var focusPermissionArea: some View {
        switch focusAuth {
        case .notDetermined:
            Button("Enable Focus access") { showFocusPrimer = true }
                .font(theme.body(size: 16))
                .foregroundStyle(theme.accent)
                .accessibilityIdentifier("enable-focus-access")
        case .denied:
            Text("Focus access is off. Turn it on in Settings to show whether a Focus is on in this widget.")
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
            Button("Open Settings") { openAppSettings() }
                .font(theme.body(size: 16))
                .foregroundStyle(theme.accent)
                .accessibilityIdentifier("open-settings-focus")
        case .authorized, .limited:
            Text("Focus access is on.")
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
        }
    }

    // MARK: Home card

    private var homeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Home")
                .font(theme.body(size: 16).weight(.semibold))
                .foregroundStyle(theme.text)
            Text("Lights, locks, doors and temperatures from Apple Home, read on this device. HomeKit only answers while Sill is open, so the widget shows values from your last visit.")
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
            homePermissionArea
            if homeBinding != nil {
                Button("Remove Home from widget") { onSaveHome(false) }
                    .font(theme.body(size: 16))
                    .foregroundStyle(theme.danger)
                    .accessibilityIdentifier("remove-home")
            } else if homeAuth == .authorized {
                Button("Show Home in widget") { onSaveHome(true) }
                    .font(theme.body(size: 16))
                    .foregroundStyle(theme.accent)
                    .accessibilityIdentifier("save-home")
            }
            if let fetched = homeSnapshot?.fetchedAt {
                Text(homeSnapshot?.freshness(at: .now) == .stale
                     ? "Last updated \(dayTime(fetched)). Open Sill to refresh."
                     : "Updated \(dayTime(fetched))")
                    .font(theme.body(size: 13))
                    .foregroundStyle(theme.textMuted)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(theme.rule, lineWidth: 1)
        }
        .accessibilityIdentifier("home-card")
    }

    @ViewBuilder
    private var homePermissionArea: some View {
        switch homeAuth {
        case .notDetermined:
            Button("Enable Home access") { showHomePrimer = true }
                .font(theme.body(size: 16))
                .foregroundStyle(theme.accent)
                .accessibilityIdentifier("enable-home-access")
        case .denied:
            Text("Home access is off. Turn it on in Settings to show your accessories in this widget.")
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
            Button("Open Settings") { openAppSettings() }
                .font(theme.body(size: 16))
                .foregroundStyle(theme.accent)
                .accessibilityIdentifier("open-settings-home")
        case .authorized, .limited:
            Text("Home access is on.")
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
        }
    }

    // MARK: Music card

    private var musicCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Music")
                .font(theme.body(size: 16).weight(.semibold))
                .foregroundStyle(theme.text)
            Text("Songs you recently played or play most in Apple Music, read on this device. Sill only reads titles, artists and albums.")
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
            musicPermissionArea
            if musicBinding != nil {
                Button("Remove music from widget") { onSaveMusic(nil) }
                    .font(theme.body(size: 16))
                    .foregroundStyle(theme.danger)
                    .accessibilityIdentifier("remove-music")
            }
            if let fetched = musicSnapshot?.fetchedAt {
                Text("Updated \(dayTime(fetched))")
                    .font(theme.body(size: 13))
                    .foregroundStyle(theme.textMuted)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(theme.rule, lineWidth: 1)
        }
        .accessibilityIdentifier("music-card")
    }

    @ViewBuilder
    private var musicPermissionArea: some View {
        switch musicAuth {
        case .notDetermined:
            Button("Enable Apple Music access") { showMusicPrimer = true }
                .font(theme.body(size: 16))
                .foregroundStyle(theme.accent)
                .accessibilityIdentifier("enable-music-access")
        case .denied:
            Text("Apple Music access is off. Turn it on in Settings to show your music in this widget.")
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
            Button("Open Settings") { openAppSettings() }
                .font(theme.body(size: 16))
                .foregroundStyle(theme.accent)
                .accessibilityIdentifier("open-settings-music")
        case .authorized, .limited:
            Picker("Music source", selection: $musicMode) {
                Text("Recently played").tag("recent")
                Text("Heavy rotation").tag("heavyRotation")
            }
            .accessibilityIdentifier("music-mode")
            HStack {
                Spacer()
                Button("Save music") {
                    onSaveMusic(MusicBinding(mode: musicMode))
                }
                .font(theme.body(size: 16))
                .foregroundStyle(theme.accent)
                .accessibilityIdentifier("save-music")
            }
        }
    }

    private var motionFreshnessText: String {
        guard let snap = motionSnapshot else { return "Not fetched yet" }
        switch snap.freshness(at: .now) {
        case .fresh:
            return "Updated \(dayTime(snap.fetchedAt ?? .now)) \u{00B7} Motion"
        case .stale:
            if !snap.lastAttemptSucceeded, let last = snap.lastAttemptAt {
                return "Stale \u{00B7} last try failed \(time(last))"
            }
            if let fetched = snap.fetchedAt {
                return "Stale \u{00B7} updated \(dayTime(fetched))"
            }
            return "Stale"
        case .none:
            if !snap.lastAttemptSucceeded, let last = snap.lastAttemptAt {
                return "Not fetched \u{00B7} failed \(time(last))"
            }
            return "Not fetched yet"
        }
    }

    // MARK: Feed card

    private var feedCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Shared feed")
                .font(theme.body(size: 16).weight(.semibold))
                .foregroundStyle(theme.text)
            Text("Values a Shortcut pushes on this device. Map feed.<alias> to the keys your Shortcut sends. Push with an Open URL action: sill://feed/\(widget.id)?key=<key>&value=<value>")
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
            ForEach($feedMappingRows) { $row in
                HStack(spacing: 8) {
                    TextField("alias", text: $row.alias)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("feed-alias-\(row.id.uuidString)")
                    TextField("key.path", text: $row.path)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("feed-path-\(row.id.uuidString)")
                    Button {
                        feedMappingRows.removeAll { $0.id == row.id }
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .accessibilityLabel("Remove mapping")
                }
            }
            Button("Add mapping") { feedMappingRows.append(WebMappingRow()) }
                .font(theme.body(size: 16))
                .foregroundStyle(theme.accent)
                .accessibilityIdentifier("add-feed-mapping")
            if let feedSaveError {
                Text(feedSaveError)
                    .font(theme.body(size: 13))
                    .foregroundStyle(theme.danger)
            }
            HStack {
                Spacer()
                Button("Clear feed") {
                    if let store = FeedStore(appGroup: Bundle.main.appGroupID) {
                        store.remove(id: widget.id)
                    }
                    feedData = nil
                }
                .font(theme.body(size: 16))
                .foregroundStyle(theme.danger)
                .accessibilityIdentifier("clear-feed")
                Button("Save feed mappings") { saveFeedMappings() }
                    .font(theme.body(size: 16))
                    .foregroundStyle(theme.accent)
                    .accessibilityIdentifier("save-feed")
            }
            if feedBinding != nil {
                Button("Remove feed from widget") { onSaveFeed(nil) }
                    .font(theme.body(size: 16))
                    .foregroundStyle(theme.danger)
                    .accessibilityIdentifier("remove-feed")
            }
            if let feedData, !feedData.items.isEmpty {
                Text("Feed has \(feedData.items.count) item\(feedData.items.count == 1 ? "" : "s") \u{00B7} latest \(feedData.items.map(\.key).joined(separator: ", "))")
                    .font(theme.body(size: 13))
                    .foregroundStyle(theme.textMuted)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(theme.rule, lineWidth: 1)
        }
        .accessibilityIdentifier("feed-card")
    }

    private func saveFeedMappings() {
        var mappings: [String: String] = [:]
        for row in feedMappingRows {
            let alias = row.alias.trimmingCharacters(in: .whitespaces)
            let path = row.path.trimmingCharacters(in: .whitespaces)
            guard !alias.isEmpty, !path.isEmpty else { continue }
            mappings[alias] = path
        }
        guard !mappings.isEmpty else {
            feedSaveError = "Add at least one mapping before saving."
            return
        }
        guard mappings.count <= 16 else {
            feedSaveError = "At most 16 mappings."
            return
        }
        feedSaveError = nil
        onSaveFeed(FeedBinding(mappings: mappings))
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
        .padding(.vertical, 12)
        .frame(minHeight: 52)
        .accessibilityElement(children: .combine)
    }

    private var codeRow: some View {
        Button { showCode = true } label: {
            HStack(spacing: 12) {
                Text("Widget code")
                    .font(theme.body(size: 16))
                    .foregroundStyle(theme.text)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(theme.textMuted)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Shows the code this widget is drawn with")
        .accessibilityIdentifier("open-widget-code")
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
        dayTime(widget.updatedAt)
    }

    private func dayTime(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) {
            return "Today, \(time(date))"
        }
        if Calendar.current.isDateInYesterday(date) {
            return "Yesterday, \(time(date))"
        }
        return "\(monthDay(date)), \(time(date))"
    }

    private var weatherFreshnessText: String {
        guard let snap = weatherSnapshot else { return "Not fetched yet" }
        switch snap.freshness(at: .now) {
        case .fresh:
            guard let fetched = snap.fetchedAt else { return "Updated" }
            return "Updated \(dayTime(fetched)) · \(sourceName(for: snap))"
        case .stale:
            if !snap.lastAttemptSucceeded, let last = snap.lastAttemptAt {
                return "Stale · last try failed \(time(last))"
            }
            if let fetched = snap.fetchedAt {
                return "Stale · updated \(dayTime(fetched))"
            }
            return "Stale"
        case .none:
            if !snap.lastAttemptSucceeded, let last = snap.lastAttemptAt {
                return "Not fetched · failed \(time(last))"
            }
            return "Not fetched yet"
        }
    }

    private func sourceName(for snap: WidgetWeatherSnapshot) -> String {
        snap.source == "open-meteo" ? "Open-Meteo" : snap.source
    }

    private var calendarFreshnessText: String {
        guard let snap = calendarSnapshot else { return "Not fetched yet" }
        switch snap.freshness(at: .now, maxAge: 3600) {
        case .fresh:
            guard let fetched = snap.fetchedAt else { return "Updated" }
            return "Updated \(dayTime(fetched)) · \(calendarSourceName(for: snap))"
        case .stale:
            if !snap.lastAttemptSucceeded, let last = snap.lastAttemptAt {
                return "Stale · last try failed \(time(last))"
            }
            if let fetched = snap.fetchedAt {
                return "Stale · updated \(dayTime(fetched))"
            }
            return "Stale"
        case .none:
            if !snap.lastAttemptSucceeded, let last = snap.lastAttemptAt {
                return "Not fetched · failed \(time(last))"
            }
            return "Not fetched yet"
        }
    }

    private func calendarSourceName(for snap: WidgetCalendarSnapshot) -> String {
        snap.source == "eventkit" ? "EventKit" : snap.source
    }

    private var healthFreshnessText: String {
        HealthDisplayText.freshnessText(
            snapshot: healthSnapshot,
            metricNames: healthMetricNames,
            now: .now,
            accessAnswered: !healthStatuses.isEmpty && healthStatuses.values.allSatisfy { $0 == .authorized }
        )
    }

    private var webFreshnessText: String {
        WebDisplayText.freshnessText(
            snapshot: webSnapshot,
            maxAge: TimeInterval((webBinding?.refreshMinutes ?? 30) * 60),
            now: .now
        )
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

    private func saveWeb() {
        let url = webURLText.trimmingCharacters(in: .whitespacesAndNewlines)
        let mappings = webCandidateMappings
        guard !isSavingWeb, !isTestingWeb else { return }
        if let message = webValidationError {
            webSaveError = message
            return
        }
        isSavingWeb = true
        webSaveError = nil
        onSaveWeb(WebBinding(url: url, mappings: mappings, refreshMinutes: webRefreshMinutes))
        isSavingWeb = false
    }

    private func runWebTest() {
        let url = webURLText.trimmingCharacters(in: .whitespacesAndNewlines)
        let mappings = webCandidateMappings
        guard !isTestingWeb, !isSavingWeb else { return }
        if let message = webValidationError {
            webTestResult = message
            webTestFailed = true
            return
        }
        isTestingWeb = true
        webTestFailed = false
        Task { @MainActor in
            do {
                let values = try await WebFetcher.testFetch(url: url, mappings: mappings)
                webTestResult = values.fields
                    .sorted { $0.key < $1.key }
                    .map { "\($0.key) = \(webValueSummary($0.value))" }
                    .joined(separator: ", ")
            } catch {
                webTestResult = webErrorText(error)
                webTestFailed = true
            }
            isTestingWeb = false
        }
    }

    private func webValueSummary(_ value: WebJSONValue) -> String {
        switch value {
        case .null:
            return "…"
        case let .bool(value):
            return value ? "true" : "false"
        case let .number(value):
            if value == value.rounded(.towardZero), abs(value) <= 9_007_199_254_740_991 {
                return String(Int64(value))
            }
            return String(value)
        case let .string(value):
            return value
        case .array, .object:
            return "…"
        }
    }

    private func webErrorText(_ error: Error) -> String {
        guard let fetchError = error as? WebFetchError else {
            return error.localizedDescription
        }
        switch fetchError {
        case .tooLarge:
            return "That response is too large."
        case let .invalidURL(message):
            return message
        case .privateAddress:
            return "That address points to a private or reserved network."
        case .redirectRejected:
            return "A redirect was rejected."
        case let .httpStatus(code):
            return "The server replied with status \(code)."
        case .timedOut:
            return "The fetch timed out."
        case .invalidJSON:
            return "The response was not JSON with those fields."
        case let .transport(message):
            return message
        }
    }

    private func saveWeather() {
        let trimmed = placeText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isSavingWeather else { return }
        if trimmed.count > 200 {
            weatherSaveError = "That place name is too long."
            return
        }
        let imperial = unitsIsImperial
        isSavingWeather = true
        weatherSaveError = nil
        Task { @MainActor in
            do {
                let result = try await OpenMeteoWeatherClient().geocode(place: trimmed)
                let display = result.country.map { "\(result.name), \($0)" } ?? result.name
                onSaveWeather(WeatherBinding(
                    place: display,
                    latitude: result.latitude,
                    longitude: result.longitude,
                    units: imperial ? .imperial : .metric
                ))
            } catch {
                weatherSaveError = "Couldn't find that place. Check the name and your connection."
            }
            isSavingWeather = false
        }
    }

    private func reloadDesign() {
        design = try? JSONDecoder().decode(
            WidgetDesign.self, from: Data(widget.designJSON.utf8)
        )
        hasLoadedDesign = true
        let directory = PhoneValues.snapshotDirectory
        weatherSnapshot = directory.flatMap { WeatherSnapshotStore(directory: $0).read(id: widget.id) }
        calendarSnapshot = directory.flatMap { CalendarSnapshotStore(directory: $0).read(id: widget.id) }
        reloadPermissionStatuses()
        widgetState = directory.flatMap { WidgetStateStore(directory: $0).read(id: widget.id) }
        healthSnapshot = directory.flatMap { HealthSnapshotStore(directory: $0).read(id: widget.id) }
        webSnapshot = directory.flatMap { WebSnapshotStore(directory: $0).read(id: widget.id) }
        locationSnapshot = directory.flatMap { LocationSnapshotStore(directory: $0).read(id: widget.id) }
        contactsSnapshot = directory.flatMap { ContactsSnapshotStore(directory: $0).read(id: widget.id) }
        photoSnapshot = directory.flatMap { PhotoSnapshotStore(directory: $0).read(id: widget.id) }
        motionSnapshot = directory.flatMap { MotionSnapshotStore(directory: $0).read(id: widget.id) }
        focusSnapshot = directory.flatMap { FocusSnapshotStore(directory: $0).read(id: widget.id) }
        musicSnapshot = directory.flatMap { MusicSnapshotStore(directory: $0).read(id: widget.id) }
        homeSnapshot = directory.flatMap { HomeSnapshotStore(directory: $0).read() }
        feedData = directory.flatMap { FeedStore(directory: $0).read(id: widget.id) }
        if seededPhotosWidgetID != widget.id {
            seededPhotosWidgetID = widget.id
            photoMode = photosBinding?.mode ?? "random"
        }
        if seededMusicWidgetID != widget.id {
            seededMusicWidgetID = widget.id
            musicMode = musicBinding?.mode ?? "recent"
        }
        if seededFeedWidgetID != widget.id {
            seededFeedWidgetID = widget.id
            if let binding = feedBinding {
                feedMappingRows = binding.mappings
                    .sorted { $0.key < $1.key }
                    .map { WebMappingRow(alias: $0.key, path: $0.value) }
            } else {
                feedMappingRows = []
            }
        }
        if seededContactsWidgetID != widget.id {
            seededContactsWidgetID = widget.id
            if let binding = contactsBinding {
                contactsAllEnabled = binding.contactIDs.isEmpty
                selectedContactIDs = Set(binding.contactIDs)
                contactsLimit = binding.limit
            } else {
                contactsAllEnabled = true
                selectedContactIDs = []
                contactsLimit = 10
            }
        }
        if contactsAuth == .authorized {
            loadBirthdayContacts()
        }
        // Status-only read (never prompts) for the binding's metrics, so the
        // connect flow can hide once every metric is authorized. A result
        // for a superseded binding is dropped.
        let metrics = bindingMetricSet
        if metrics.isEmpty {
            healthStatuses = [:]
        } else {
            Task { @MainActor in
                let statuses = await PermissionCenter.healthStatuses(metrics: metrics)
                guard bindingMetricSet == metrics else { return }
                healthStatuses = statuses
            }
        }
        // Seed the web fields only when the loaded binding changes (or the
        // widget does), so a refresh notification re-reading the same
        // design never clobbers edits in progress.
        if seededWebBinding != webBinding || seededWidgetID != widget.id {
            seededWebBinding = webBinding
            if let binding = webBinding {
                webURLText = binding.url
                webRefreshMinutes = binding.refreshMinutes
                // A seeded binding may legally exceed the stepper's usual
                // 10080 cap (there is no spec maximum); raise the bound to
                // include it so the seeded value is in range and an
                // untouched save preserves it.
                webRefreshUpperBound = max(10080, binding.refreshMinutes)
                webMappingRows = binding.mappings
                    .sorted { $0.key < $1.key }
                    .map { WebMappingRow(alias: $0.key, path: $0.value) }
            } else {
                webURLText = ""
                webRefreshMinutes = 30
                webRefreshUpperBound = 10080
                webMappingRows = []
            }
        }
        if seededWidgetID != widget.id {
            seededWidgetID = widget.id
            if let binding = weatherBinding {
                placeText = binding.place
                unitsIsImperial = binding.units == .imperial
            } else {
                unitsIsImperial = WeatherUnitSystem.localeDefault == .imperial
            }
            if let binding = calendarBinding {
                selectedCalendarID = binding.calendarID
                lookaheadDays = binding.lookaheadDays
            }
        }
        if let selectedSize, !availableSizes.contains(selectedSize) {
            self.selectedSize = nil
        }
    }
}
