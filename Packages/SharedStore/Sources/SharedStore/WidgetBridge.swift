import Foundation

#if canImport(WidgetKit)
import WidgetKit
#endif

public extension Bundle {
    /// The App Group named in Info.plist. Both the app and the widget extension
    /// carry the same value, because each bundle is a separate process.
    var appGroupID: String? {
        object(forInfoDictionaryKey: "AppGroupID") as? String
    }
}

/// The app side of the widget: write the snapshot, then ask WidgetKit to reload.
///
/// Call it after any change the widget should reflect. A widget cannot fetch on
/// its own, so this is the only thing that keeps it current while the app runs.
public enum WidgetBridge {
    /// Throws `SharedStoreError.missingAppGroup` when the App Group is not
    /// configured, which is a setup mistake worth failing loudly in debug.
    public static func publish(_ snapshot: WidgetSnapshot, appGroup: String?) throws {
        guard let store = SharedStore(appGroup: appGroup) else {
            throw SharedStoreError.missingAppGroup
        }
        try store.write(snapshot)
        reload()
    }

    public static func clear(appGroup: String?) {
        SharedStore(appGroup: appGroup)?.clear()
        reload()
    }

    /// Ask WidgetKit to re-read the App Group after the app changed its design
    /// files. Rate limited by the system, so call it after a real change only.
    public static func reload() {
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    /// One widget on the Home Screen or Lock Screen and the design it shows.
    public struct Placed: Sendable, Equatable {
        public let kind: String
        public let designID: String?

        public init(kind: String, designID: String?) {
            self.kind = kind
            self.designID = designID
        }
    }

    /// Lists the placed widgets. The widget extension sets it once at launch,
    /// because only it knows its configuration intents. Nil in the app.
    nonisolated(unsafe) public static var placedWidgets: (@Sendable () async -> [Placed])?

    /// After a tap on a widget button. iOS redraws the tapped widget for free,
    /// but every other reload asked for by the extension spends that widget's
    /// daily refreshes (seen in the device log), so ask only for the kinds
    /// that show the same design.
    static func reloadCopies(of designID: String) async {
        guard let placedWidgets else { return reload() }
        #if canImport(WidgetKit)
        for kind in kindsToReload(designID, placed: await placedWidgets()) {
            WidgetCenter.shared.reloadTimelines(ofKind: kind)
        }
        #endif
    }

    /// Empty when the design is placed once: that is the tapped widget.
    static func kindsToReload(_ designID: String, placed: [Placed]) -> [String] {
        let copies = placed.filter { $0.designID == designID }
        return copies.count > 1 ? Set(copies.map(\.kind)).sorted() : []
    }
}
