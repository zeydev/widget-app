import AppIntents
import Foundation
import SharedStore

/// A published Sill widget, as the Update Sill Widget action lists it.
/// The id is the saved widget's id, the same id `sill://feed/<id>` uses.
///
/// The widget extension's design entities are per size and live in the
/// extension target, which the app cannot import, so this is a minimal
/// size-agnostic entity over the same App Group design index.
struct SillWidgetEntity: AppEntity, Equatable, Sendable {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Sill widget")
    static var defaultQuery = SillWidgetQuery()

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }

    init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

/// Lists published designs from the App Group index. Deleted widgets are
/// not offered and do not resolve, so a Shortcut pointing at a deleted
/// widget fails instead of writing an orphan feed file.
struct SillWidgetQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [SillWidgetEntity] {
        guard !(await WidgetPause.current()).isPaused else { return [] }
        guard let index = DesignStore(appGroup: Bundle.main.appGroupID)?.readIndex() else { return [] }
        return identifiers.compactMap { id in
            index.summary(id: id).map { SillWidgetEntity(id: $0.id, name: $0.name) }
        }
    }

    func suggestedEntities() async throws -> [SillWidgetEntity] {
        guard !(await WidgetPause.current()).isPaused else { return [] }
        guard let index = DesignStore(appGroup: Bundle.main.appGroupID)?.readIndex() else { return [] }
        return index.designs.map { SillWidgetEntity(id: $0.id, name: $0.name) }
    }
}

enum UpdateSillWidgetError: Error, CustomLocalizedStringResourceConvertible {
    case planRequired
    case emptyKey
    case widgetNotFound
    case writeFailed

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .planRequired: return "Open Sill to check your Sill Pro subscription."
        case .emptyKey: return "Add a key so the widget knows which value this is."
        case .widgetNotFound: return "That Sill widget no longer exists."
        case .writeFailed: return "Sill couldn't save the value. Try again."
        }
    }
}

/// Pushes one value into a widget's feed without opening the app, so a
/// Shortcuts automation can update a feed-bound widget in the background.
/// Same write as `sill://feed/<id>?key=<k>&value=<v>`: the value is parsed
/// by `FeedStore.parsePushedValue` (JSON first, plain string fallback),
/// appended with the 30-day prune, and timelines reload.
// VERIFY: an AppIntent in the app target with openAppWhenRun false runs in
// the app process in the background from Shortcuts, and the App Group
// container is reachable there.
struct UpdateSillWidgetIntent: AppIntent {
    static var title: LocalizedStringResource { "Update Sill Widget" }
    static var description: IntentDescription {
        IntentDescription(
            "Sends a value to one of your Sill widgets without opening Sill. The widget shows it through its feed, under the key you choose. Text that is valid JSON is stored as JSON; anything else is stored as text."
        )
    }
    static var openAppWhenRun: Bool { false }

    @Parameter(title: "Widget")
    var widget: SillWidgetEntity

    @Parameter(title: "Key")
    var key: String

    @Parameter(title: "Value")
    var value: String

    static var parameterSummary: some ParameterSummary {
        Summary("Set \(\.$key) to \(\.$value) on \(\.$widget)")
    }

    func perform() async throws -> some IntentResult {
        guard !(await WidgetPause.current()).isPaused else { throw UpdateSillWidgetError.planRequired }
        guard !key.isEmpty else { throw UpdateSillWidgetError.emptyKey }
        let appGroup = Bundle.main.appGroupID
        guard let index = DesignStore(appGroup: appGroup)?.readIndex(),
              index.summary(id: widget.id) != nil
        else { throw UpdateSillWidgetError.widgetNotFound }
        guard let store = FeedStore(appGroup: appGroup) else { throw UpdateSillWidgetError.writeFailed }
        do {
            try store.append(
                id: widget.id, key: key, value: FeedStore.parsePushedValue(value), source: "shortcuts"
            )
        } catch {
            throw UpdateSillWidgetError.writeFailed
        }
        WidgetBridge.reload()
        return .result()
    }
}

/// Surfaces the action in the Shortcuts app under Sill without any setup.
// VERIFY: AppShortcut(intent:phrases:shortTitle:systemImageName:) on iOS 17;
// every phrase must contain \(.applicationName).
struct SillAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: UpdateSillWidgetIntent(),
            phrases: ["Update a \(.applicationName) widget"],
            shortTitle: "Update Sill Widget",
            systemImageName: "square.and.pencil"
        )
    }
}
