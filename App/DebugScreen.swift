import SharedStore
import SwiftUI
import UIKit
import WidgetCore

/// A bare debug screen. It exists to prove the pipeline: decode a design, draw it
/// at each size with the real renderer, save it, update it, undo, delete, and
/// publish it to the widget. It is not a product screen.
struct DebugScreen: View {
    let library: WidgetLibrary

    @State private var examples: [ExampleWidget] = []
    @State private var saved: [SavedWidget] = []
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            List {
                Section("Examples") {
                    ForEach(examples) { example in
                        NavigationLink {
                            WidgetDetailScreen(library: library, source: .example(example.id))
                        } label: {
                            Text(example.name)
                        }
                    }
                }

                Section("Library") {
                    if saved.isEmpty {
                        Text("Nothing saved yet.").foregroundStyle(.secondary)
                    }
                    ForEach(saved, id: \.id) { widget in
                        NavigationLink {
                            WidgetDetailScreen(library: library, source: .saved(widget.id))
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(widget.name)
                                Text(widget.updatedAt, format: .dateTime.month().day().hour().minute())
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                Section("App Group") {
                    if library.publishesToAppGroup {
                        Text("Publishing designs to the shared container.")
                    } else {
                        Text("No App Group. Set AppGroupID and the shared group entitlement on both targets.")
                            .foregroundStyle(.red)
                    }
                    if let problem {
                        Text(problem).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Sill debug")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Reload widgets") { library.publish() }
                }
            }
            .onAppear(perform: reload)
        }
    }

    private func reload() {
        examples = ExampleLibrary.load()
        do {
            saved = try library.savedWidgets()
            problem = nil
            // Heal a missing App Group after an update or a fresh install.
            library.publish()
        } catch {
            problem = "Could not read the library: \(error.localizedDescription)"
        }
    }
}

enum DebugSource: Hashable {
    case example(String)
    case saved(String)
}

struct WidgetDetailScreen: View {
    let library: WidgetLibrary
    let source: DebugSource

    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var designJSON: String?
    @State private var design: WidgetDesign?
    @State private var widgetID: String?
    @State private var savedName: String?
    @State private var versionCount = 0
    @State private var dark = false
    @State private var confirmDelete = false
    @State private var message: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                status
                if let design {
                    ForEach(WidgetSize.allCases, id: \.rawValue) { size in
                        if design.layout(for: size) != nil {
                            sizePreview(design: design, size: size)
                        }
                    }
                    Toggle("Dark appearance", isOn: $dark)
                }
                actions
                if let message {
                    Text(message).font(.footnote).foregroundStyle(.secondary)
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: load)
        .confirmationDialog(
            "Delete this widget?",
            isPresented: $confirmDelete,
            titleVisibility: .visible
        ) {
            Button("Delete permanently", role: .destructive) { deletePermanently() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The widget, its versions, and its widget files are removed. This cannot be undone.")
        }
    }

    @ViewBuilder private var status: some View {
        if let design {
            Text("Decoded \(design.name), version \(design.version).")
                .font(.footnote)
            Text("Layouts: \(layoutNames(design))")
                .font(.footnote)
                .foregroundStyle(.secondary)
            if versionCount > 0 {
                Text("Versions: \(versionCount)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } else if designJSON != nil {
            Text("This design did not decode.")
                .font(.footnote)
                .foregroundStyle(.red)
        } else {
            Text("Nothing selected.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var actions: some View {
        switch source {
        case .example:
            Button("Save to library") { save() }
                .disabled(design == nil || savedName != nil)
            if let savedName {
                Text("Saved as \(savedName).").font(.footnote)
            }
        case .saved:
            Button("Update from clipboard") { updateFromClipboard() }
                .disabled(design == nil)
            Button("Revert to previous version") { revert() }
                .disabled(versionCount < 2)
            Button("Delete permanently", role: .destructive) { confirmDelete = true }
        }
    }

    private func sizePreview(design: WidgetDesign, size: WidgetSize) -> some View {
        let width = min(CGFloat(size.referenceWidth), 330)
        let scale = width / CGFloat(size.referenceWidth)
        return VStack(alignment: .leading, spacing: 6) {
            Text(size.rawValue.capitalized)
                .font(.caption)
                .foregroundStyle(.secondary)
            WidgetView(
                design: design,
                size: size,
                now: .now,
                timeZone: .current,
                weather: widgetID.flatMap { id in WeatherSnapshotStore(appGroup: Bundle.main.appGroupID)?.read(id: id)?.values?.weatherData },
                health: widgetID.flatMap { id in HealthSnapshotStore(appGroup: Bundle.main.appGroupID)?.read(id: id)?.healthData(at: .now, calendar: .current) },
                calendarData: widgetID.flatMap { id in CalendarSnapshotStore(appGroup: Bundle.main.appGroupID)?.read(id: id)?.contextData },
                colorScheme: dark ? .dark : .light,
                imageResolver: assetImageResolver(appGroup: Bundle.main.appGroupID),
                state: widgetID.flatMap { id in WidgetStateStore(appGroup: Bundle.main.appGroupID)?.read(id: id) }
            )
            .frame(width: width, height: CGFloat(size.referenceHeight) * scale)
            .border(Color.secondary.opacity(0.4))
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private func layoutNames(_ design: WidgetDesign) -> String {
        WidgetSize.allCases
            .filter { design.layout(for: $0) != nil }
            .map(\.rawValue)
            .joined(separator: ", ")
    }

    private func load() {
        switch source {
        case let .example(id):
            guard let example = ExampleLibrary.load().first(where: { $0.id == id }) else {
                message = "The example is no longer bundled."
                return
            }
            title = example.name
            design = example.design
            designJSON = example.designJSON
        case let .saved(id):
            do {
                guard let widget = try library.widget(id: id) else {
                    message = "This widget is gone."
                    return
                }
                title = widget.name
                widgetID = widget.id
                designJSON = widget.designJSON
                design = try JSONDecoder().decode(
                    WidgetDesign.self, from: Data(widget.designJSON.utf8)
                )
                versionCount = library.versions(id: id).count
            } catch {
                message = "Could not read the widget: \(error.localizedDescription)"
            }
        }
    }

    private func save() {
        guard let design, let designJSON else { return }
        do {
            let widget = try library.save(design: designJSON, name: design.name)
            savedName = widget.name
            message = "Saved. It is now in the library and in the App Group."
        } catch {
            message = "Could not save: \(error.localizedDescription)"
        }
    }

    private func updateFromClipboard() {
        guard let id = widgetID else { return }
        guard let text = UIPasteboard.general.string, !text.isEmpty else {
            message = "The clipboard is empty. Copy a design JSON first."
            return
        }
        guard (try? JSONDecoder().decode(WidgetDesign.self, from: Data(text.utf8))) != nil else {
            message = "The clipboard does not hold a valid design."
            return
        }
        do {
            try library.update(id: id, design: text, note: "Pasted from the clipboard")
            apply(text, to: id)
            message = "Updated. A new version was written."
        } catch {
            message = "Could not update: \(error.localizedDescription)"
        }
    }

    private func revert() {
        guard let id = widgetID else { return }
        let versions = library.versions(id: id)
        guard versions.count > 1 else {
            message = "There is no earlier version."
            return
        }
        let target = versions[1]
        do {
            try library.revert(id: id, to: target.id)
            if let widget = try library.widget(id: id) {
                apply(widget.designJSON, to: id)
            }
            message = "Reverted to \(target.note)."
        } catch {
            message = "Could not revert: \(error.localizedDescription)"
        }
    }

    private func deletePermanently() {
        guard let id = widgetID else { return }
        do {
            try library.deletePermanently(id: id)
            dismiss()
        } catch {
            message = "Could not delete: \(error.localizedDescription)"
        }
    }

    private func apply(_ json: String, to id: String) {
        designJSON = json
        design = try? JSONDecoder().decode(WidgetDesign.self, from: Data(json.utf8))
        versionCount = library.versions(id: id).count
    }
}
