import Foundation
import AppIntents
import OSLog
import SharedStore
import WidgetCore

private let pickerLog = Logger(subsystem: "com.zeydev.sill.widget", category: "DesignPicker")

/// A saved Sill design, as the Edit Widget picker sees it. The id is the saved
/// widget's id, so the timeline provider can load `designs/<id>.json`.
///
/// One entity type per widget family: WidgetKit resolves the picker through
/// the entity's `defaultQuery`, so each family needs its own entity type with
/// its own size-filtered query. (A per-parameter `query:` with a stored size
/// property failed on device: the sheet flashed "Loading..." and retracted.)
struct SmallDesignEntity: AppEntity, Equatable, Sendable {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Design")
    static var defaultQuery = SmallDesignQuery()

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

struct MediumDesignEntity: AppEntity, Equatable, Sendable {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Design")
    static var defaultQuery = MediumDesignQuery()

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

struct LargeDesignEntity: AppEntity, Equatable, Sendable {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Design")
    static var defaultQuery = LargeDesignQuery()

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

struct ExtraLargeDesignEntity: AppEntity, Equatable, Sendable {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Design")
    static var defaultQuery = ExtraLargeDesignQuery()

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

/// Shared picker reads. The size is a type-level constant per conforming
/// query (no stored property), so the framework can always reconstruct the
/// query in the extension process.
private func resolveDesigns(ids: [String]) -> [(id: String, name: String)] {
    guard let store = DesignStore(appGroup: Bundle.main.appGroupID) else {
        pickerLog.error("resolve: no App Group store (appGroupID=\(Bundle.main.appGroupID ?? "nil", privacy: .public))")
        return []
    }
    let index = store.readIndex()
    let removed = store.readRemoved()
    pickerLog.debug("resolve ids=\(ids, privacy: .public) index=\(index == nil ? "nil" : "\(index!.designs.count)") removed=\(removed.count)")
    return ids.compactMap { id in
        if let summary = index?.summary(id: id) {
            return (summary.id, summary.name)
        }
        // A tombstone resolves too, so a placed widget can tell "deleted"
        // apart from "never chosen" and draw the removed placeholder.
        if let tombstone = removed.first(where: { $0.id == id }) {
            return (tombstone.id, tombstone.name)
        }
        return nil
    }
}

private func suggestedDesigns(size: WidgetSize) async -> [(id: String, name: String)] {
    guard !(await WidgetPause.current()).isPaused else { return [] }
    guard let store = DesignStore(appGroup: Bundle.main.appGroupID) else {
        pickerLog.error("suggested \(size.rawValue, privacy: .public): no App Group store (appGroupID=\(Bundle.main.appGroupID ?? "nil", privacy: .public))")
        return []
    }
    guard let index = store.readIndex() else {
        pickerLog.error("suggested \(size.rawValue, privacy: .public): index.json missing/unreadable at \(store.indexURL.path, privacy: .public)")
        return []
    }
    let out = index.designs
        .filter { $0.sizes.contains(size.rawValue) }
        .map { (id: $0.id, name: $0.name) }
    pickerLog.debug("suggested \(size.rawValue, privacy: .public): \(out.count, privacy: .public) of \(index.designs.count, privacy: .public) published")
    return out
}

struct SmallDesignQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [SmallDesignEntity] {
        resolveDesigns(ids: identifiers).map { SmallDesignEntity(id: $0.id, name: $0.name) }
    }

    func suggestedEntities() async throws -> [SmallDesignEntity] {
        await suggestedDesigns(size: .small).map { SmallDesignEntity(id: $0.id, name: $0.name) }
    }

    /// Without a default the system cannot construct the configuration
    /// intent for a freshly added widget, and the Edit Widget sheet spins
    /// on "Loading..." forever (seen on device; every Apple sample
    /// implements this). First suggested design for this size wins.
    func defaultResult() async -> SmallDesignEntity? {
        try? await suggestedEntities().first
    }
}

struct MediumDesignQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [MediumDesignEntity] {
        resolveDesigns(ids: identifiers).map { MediumDesignEntity(id: $0.id, name: $0.name) }
    }

    func suggestedEntities() async throws -> [MediumDesignEntity] {
        await suggestedDesigns(size: .medium).map { MediumDesignEntity(id: $0.id, name: $0.name) }
    }

    func defaultResult() async -> MediumDesignEntity? {
        try? await suggestedEntities().first
    }
}

struct LargeDesignQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [LargeDesignEntity] {
        resolveDesigns(ids: identifiers).map { LargeDesignEntity(id: $0.id, name: $0.name) }
    }

    func suggestedEntities() async throws -> [LargeDesignEntity] {
        await suggestedDesigns(size: .large).map { LargeDesignEntity(id: $0.id, name: $0.name) }
    }

    func defaultResult() async -> LargeDesignEntity? {
        try? await suggestedEntities().first
    }
}

struct ExtraLargeDesignQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [ExtraLargeDesignEntity] {
        resolveDesigns(ids: identifiers).map { ExtraLargeDesignEntity(id: $0.id, name: $0.name) }
    }

    func suggestedEntities() async throws -> [ExtraLargeDesignEntity] {
        suggestedDesigns(size: .extraLarge).map { ExtraLargeDesignEntity(id: $0.id, name: $0.name) }
    }

    func defaultResult() async -> ExtraLargeDesignEntity? {
        try? await suggestedEntities().first
    }
}

/// What one widget family needs from its configuration intent: the chosen
/// design's id, whatever entity type the family uses.
protocol DesignSelecting {
    var designID: String? { get }
}

// One intent per family, each bound to its family's entity type whose
// defaultQuery filters by that family's size.

struct SelectSmallDesignIntent: WidgetConfigurationIntent, DesignSelecting {
    static var title: LocalizedStringResource { "Small widget design" }
    static var description: IntentDescription {
        IntentDescription("Choose the design this small Sill widget draws.")
    }

    @Parameter(title: "Design")
    var design: SmallDesignEntity?

    var designID: String? { design?.id }

    init() {}
}

struct SelectMediumDesignIntent: WidgetConfigurationIntent, DesignSelecting {
    static var title: LocalizedStringResource { "Medium widget design" }
    static var description: IntentDescription {
        IntentDescription("Choose the design this medium Sill widget draws.")
    }

    @Parameter(title: "Design")
    var design: MediumDesignEntity?

    var designID: String? { design?.id }

    init() {}
}

struct SelectLargeDesignIntent: WidgetConfigurationIntent, DesignSelecting {
    static var title: LocalizedStringResource { "Large widget design" }
    static var description: IntentDescription {
        IntentDescription("Choose the design this large Sill widget draws.")
    }

    @Parameter(title: "Design")
    var design: LargeDesignEntity?

    var designID: String? { design?.id }

    init() {}
}

struct SelectExtraLargeDesignIntent: WidgetConfigurationIntent, DesignSelecting {
    static var title: LocalizedStringResource { "Extra large widget design" }
    static var description: IntentDescription {
        IntentDescription("Choose the design this extra large Sill widget draws.")
    }

    @Parameter(title: "Design")
    var design: ExtraLargeDesignEntity?

    var designID: String? { design?.id }

    init() {}
}

private let emptyChoice = (id: "sill.no-compatible-design", name: "Save a widget with text, an icon or a ring in Sill")

private func lockScreenChoices(ids: [String]) -> [(id: String, name: String)] {
    if ids == [emptyChoice.id] { return [emptyChoice] }
    return resolveDesigns(ids: ids)
}

private func lockScreenSuggestions(_ family: LockScreenFamily) -> [(id: String, name: String)] {
    if let store = DesignStore(appGroup: Bundle.main.appGroupID) {
        let matches = family.suggestions(in: store)
        if !matches.isEmpty { return matches.map { ($0.id, $0.name) } }
    }
    // AppEntity has no disabled or explanatory row. This choice maps to
    // no selection and never reaches a store lookup or a deep link.
    return [emptyChoice]
}

struct RectangularDesignEntity: AppEntity, Equatable, Sendable {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Design")
    static var defaultQuery = RectangularDesignQuery()
    let id: String
    let name: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct RectangularDesignQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [RectangularDesignEntity] {
        lockScreenChoices(ids: identifiers).map { RectangularDesignEntity(id: $0.id, name: $0.name) }
    }

    func suggestedEntities() async throws -> [RectangularDesignEntity] {
        lockScreenSuggestions(.rectangular).map { RectangularDesignEntity(id: $0.id, name: $0.name) }
    }

    func defaultResult() async -> RectangularDesignEntity? {
        try? await suggestedEntities().first
    }
}

struct SelectRectangularDesignIntent: WidgetConfigurationIntent, DesignSelecting {
    static var title: LocalizedStringResource { "Rectangular Lock Screen design" }
    @Parameter(title: "Design") var design: RectangularDesignEntity?
    var designID: String? { design.flatMap { $0.id == emptyChoice.id ? nil : $0.id } }
    init() {}
}

struct CircularDesignEntity: AppEntity, Equatable, Sendable {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Design")
    static var defaultQuery = CircularDesignQuery()
    let id: String
    let name: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct CircularDesignQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [CircularDesignEntity] {
        lockScreenChoices(ids: identifiers).map { CircularDesignEntity(id: $0.id, name: $0.name) }
    }

    func suggestedEntities() async throws -> [CircularDesignEntity] {
        lockScreenSuggestions(.circular).map { CircularDesignEntity(id: $0.id, name: $0.name) }
    }

    func defaultResult() async -> CircularDesignEntity? {
        try? await suggestedEntities().first
    }
}

struct SelectCircularDesignIntent: WidgetConfigurationIntent, DesignSelecting {
    static var title: LocalizedStringResource { "Circular Lock Screen design" }
    @Parameter(title: "Design") var design: CircularDesignEntity?
    var designID: String? { design.flatMap { $0.id == emptyChoice.id ? nil : $0.id } }
    init() {}
}
