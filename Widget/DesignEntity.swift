import AppIntents
import SharedStore
import WidgetCore

/// A saved Sill design, as the Edit Widget picker sees it. The id is the saved
/// widget's id, so the timeline provider can load `designs/<id>.json`.
struct DesignEntity: AppEntity, Equatable, Sendable {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Design")

    // The three widget intents pass their own size-filtered query, so this
    // default is only a fallback for the framework.
    static var defaultQuery = DesignQuery(size: .small)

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

/// Reads the App Group index, never the app database. `suggestedEntities` is
/// what Edit Widget lists, so it only offers designs with a layout for this
/// widget's size.
struct DesignQuery: EntityQuery {
    let size: WidgetSize

    /// The protocol requires a zero-argument initializer. Every widget intent
    /// passes its own size-filtered query; this one is only a fallback.
    init() {
        size = .small
    }

    init(size: WidgetSize) {
        self.size = size
    }

    private var store: DesignStore? {
        DesignStore(appGroup: Bundle.main.appGroupID)
    }

    func entities(for identifiers: [String]) async throws -> [DesignEntity] {
        guard let store else { return [] }
        let index = store.readIndex()
        let removed = store.readRemoved()
        return identifiers.compactMap { id in
            if let summary = index?.summary(id: id) {
                return DesignEntity(id: summary.id, name: summary.name)
            }
            // A tombstone resolves too, so a placed widget can tell "deleted"
            // apart from "never chosen" and draw the removed placeholder.
            if let tombstone = removed.first(where: { $0.id == id }) {
                return DesignEntity(id: tombstone.id, name: tombstone.name)
            }
            return nil
        }
    }

    func suggestedEntities() async throws -> [DesignEntity] {
        guard let store, let index = store.readIndex() else { return [] }
        return index.designs
            .filter { $0.sizes.contains(size.rawValue) }
            .map { DesignEntity(id: $0.id, name: $0.name) }
    }

    /// Without a default the system cannot construct the configuration
    /// intent for a freshly added widget, and the Edit Widget sheet spins
    /// on "Loading..." forever (seen on device; every Apple sample
    /// implements this). First suggested design for this size wins.
    func defaultResult() async -> DesignEntity? {
        try? await suggestedEntities().first
    }
}

/// What one widget family needs from its configuration intent.
protocol DesignSelecting {
    var design: DesignEntity? { get }
}

// One intent per family. App Intents resolves an entity parameter through the
// query attached to that parameter, so a shared intent cannot filter by family.
// The picker therefore offers only designs that fit the widget being edited.

struct SelectSmallDesignIntent: WidgetConfigurationIntent, DesignSelecting {
    static var title: LocalizedStringResource { "Small widget design" }
    static var description: IntentDescription {
        IntentDescription("Choose the design this small Sill widget draws.")
    }

    // VERIFY: the `query:` form of @Parameter is the documented way to attach a
    // size-filtered EntityQuery to one parameter.
    @Parameter(title: "Design", query: DesignQuery(size: .small))
    var design: DesignEntity?

    init() {}
}

struct SelectMediumDesignIntent: WidgetConfigurationIntent, DesignSelecting {
    static var title: LocalizedStringResource { "Medium widget design" }
    static var description: IntentDescription {
        IntentDescription("Choose the design this medium Sill widget draws.")
    }

    @Parameter(title: "Design", query: DesignQuery(size: .medium))
    var design: DesignEntity?

    init() {}
}

struct SelectLargeDesignIntent: WidgetConfigurationIntent, DesignSelecting {
    static var title: LocalizedStringResource { "Large widget design" }
    static var description: IntentDescription {
        IntentDescription("Choose the design this large Sill widget draws.")
    }

    @Parameter(title: "Design", query: DesignQuery(size: .large))
    var design: DesignEntity?

    init() {}
}
