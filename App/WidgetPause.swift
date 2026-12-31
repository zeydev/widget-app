import Foundation
import SharedStore

// Compiled into the app and the widget extension (see project.yml).

/// Whether placed widgets are paused right now. The rule is in SharedStore;
/// this file also honors the Developer menu simulation.
enum WidgetPause {
    /// The Developer menu, and so the simulated pause, exists only here. An App
    /// Store build ignores a simulation left on by a test build.
    #if DEBUG || SILL_TESTFLIGHT
    private static let allowsSimulation = true
    #else
    private static let allowsSimulation = false
    #endif

    static func current(now: Date = .now) async -> WidgetPauseState {
        if isSimulated { return WidgetAccessRule.paused(now: now) }
        return await WidgetAccessRule.current(appGroup: Bundle.main.appGroupID)
    }

    /// Whether a paused card may draw instead of the design, so a placeholder
    /// must not show the design preview first.
    static var hidesDesign: Bool { isSimulated || WidgetAccessRule.isEnforced }

    private static var isSimulated: Bool {
        allowsSimulation && WidgetAccessStore(appGroup: Bundle.main.appGroupID)?.simulatesPause == true
    }
}
