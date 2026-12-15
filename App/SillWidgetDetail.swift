import DesignKit
import Foundation
import SharedStore
import SwiftUI
import UIKit
import UXKit
import WidgetCore

// MARK: - Widget detail

struct SillWidgetDetail: View {
    let widget: SavedWidget
    let createdAt: Date?
    let onEdit: (WidgetSize) -> Void
    let onPreview: (WidgetSize) -> Void
    let onGuide: (WidgetSize) -> Void
    let onDelete: () -> Void
    let onSaveWeather: (WeatherBinding) -> Void

    @Environment(\.theme) private var theme
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var design: WidgetDesign?
    @State private var selectedSize: WidgetSize?
    @State private var showDeleteConfirmation = false
    @State private var placeText = ""
    @State private var unitsIsImperial = false
    @State private var weatherSnapshot: WidgetWeatherSnapshot?
    @State private var healthSnapshot: WidgetHealthSnapshot?
    @State private var healthStatuses: [HealthPermissionMetric: PermissionAuthorization] = [:]
    @State private var showHealthPrimer = false
    @State private var isSavingWeather = false
    @State private var weatherSaveError: String?
    @State private var seededWidgetID: String?

    private var weatherBinding: WeatherBinding? {
        design?.bindings?.weather
    }

    // ponytail: literal "weather." text in the design JSON is a false positive here; acceptable because it only shows the weather card for a widget that mentions weather.
    private var showsWeatherSettings: Bool {
        weatherBinding != nil || widget.designJSON.contains("weather.")
    }

    private var healthBinding: HealthBinding? {
        design?.bindings?.health
    }

    // ponytail: literal "health." text in the design JSON is a false positive here; acceptable because it only shows the health row for a widget that mentions health.
    private var showsHealthSettings: Bool {
        healthBinding != nil || widget.designJSON.contains("health.")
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

    /// True when the connect flow should be offered: snapshot values are
    /// missing (nil or no metric) or any binding metric is not yet
    /// authorized. Not yet loaded statuses count as not authorized, so the
    /// button appears before the status task lands and settles after.
    private var needsHealthConnection: Bool {
        guard showsHealthSettings, !bindingMetricSet.isEmpty else { return false }
        let valuesMissing = healthSnapshot?.values?.hasAnyMetric != true
        let statusesIncomplete = bindingMetricSet.contains { healthStatuses[$0] != .authorized }
        return valuesMissing || statusesIncomplete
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
                if needsHealthConnection {
                    healthCard
                        .padding(.top, 16)
                }
                if showsWeatherSettings {
                    weatherCard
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
        .background(theme.background)
        .navigationTitle(widget.name)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { reloadDesign() }
        .onReceive(NotificationCenter.default.publisher(for: .sillWeatherDidRefresh)) { _ in reloadDesign() }
        .onReceive(NotificationCenter.default.publisher(for: .sillHealthDidRefresh)) { _ in reloadDesign() }
        .onChange(of: widget.id) { _, _ in
            selectedSize = nil
            reloadDesign()
        }
        .onChange(of: widget.designJSON) { _, _ in
            reloadDesign()
        }
        .sheet(isPresented: $showHealthPrimer) {
            PermissionPrimer(kind: .health, healthMetrics: bindingMetricSet) { result in
                showHealthPrimer = false
                if result == .authorized || result == .limited {
                    NotificationCenter.default.post(name: .sillHealthRefreshRequested, object: nil)
                    reloadDesign()
                }
            }
            .background(theme.background)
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
            SillWidgetTile(design: design, size: size, weather: weatherSnapshot?.values?.weatherData, health: healthSnapshot?.healthData(at: .now, calendar: .current))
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
                withAnimation(Motion.out(Motion.Duration.fast, reduceMotion: reduceMotion)) {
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
            if showsWeatherSettings {
                divider
                metaRow(title: "Weather data", value: weatherFreshnessText)
            }
            if showsHealthSettings {
                divider
                metaRow(title: "Health data", value: healthFreshnessText)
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
            Text("Pick a place to show its weather. The place and its coordinates are sent to Open-Meteo to fetch conditions, and saved with this widget. Your location is never used.")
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

    /// Connect flow, shown only while data is missing or a binding metric
    /// is not authorized. The primer is the only place that prompts; the
    /// guidance lines come from the same freshness text as the meta row.
    private var healthCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Health data")
                .font(theme.body(size: 16).weight(.semibold))
                .foregroundStyle(theme.text)
            Text(healthFreshnessText)
                .font(theme.body(size: 13))
                .foregroundStyle(theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 16) {
                Button("Connect health data") { showHealthPrimer = true }
                    .font(theme.body(size: 16))
                    .foregroundStyle(theme.accent)
                    .accessibilityIdentifier("connect-health-data")
                // Mirrors the Settings permission rows: once the system
                // answer is known only iOS Settings can change it.
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .font(theme.body(size: 16))
                .foregroundStyle(theme.accent)
                .accessibilityIdentifier("open-health-settings")
                Spacer(minLength: 8)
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

    private var healthFreshnessText: String {
        HealthDisplayText.freshnessText(
            snapshot: healthSnapshot,
            metricNames: healthMetricNames,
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
        weatherSnapshot = WeatherSnapshotStore(appGroup: Bundle.main.appGroupID)?.read(id: widget.id)
        healthSnapshot = HealthSnapshotStore(appGroup: Bundle.main.appGroupID)?.read(id: widget.id)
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
        if seededWidgetID != widget.id {
            seededWidgetID = widget.id
            if let binding = weatherBinding {
                placeText = binding.place
                unitsIsImperial = binding.units == .imperial
            } else {
                unitsIsImperial = WeatherUnitSystem.localeDefault == .imperial
            }
        }
        if let selectedSize, !availableSizes.contains(selectedSize) {
            self.selectedSize = nil
        }
    }
}
