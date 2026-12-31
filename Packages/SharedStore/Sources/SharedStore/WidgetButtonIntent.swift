import AppIntents
import Foundation

extension Notification.Name {
    /// A widget button was tapped in this process, so the app's own preview redraws.
    public static let sillWidgetStateDidChange = Notification.Name("sill.widgetStateDidChange")
}

/// The tap behind an interactive widget button.
///
/// It only rewrites the widget's state file. It never opens the app, never
/// touches the network, and never throws to the user: a tap that fails to
/// land is silent, and the next tap still works.
///
/// Parameters are primitive, so a design can only ever send values the
/// store understands; absent optional values fall back to the defaults in
/// `perform(store:now:)`. `kind` is an
/// `InteractionActionKind` raw value; `valueKind` picks which of
/// `numberValue`, `boolValue`, or `textValue` a `set` writes.
public struct WidgetButtonIntent: AppIntent {
    public static var title: LocalizedStringResource { "Widget button" }

    // VERIFY: openAppWhenRun is the standard AppIntents switch for keeping a
    // widget tap from opening the app; confirm on device.
    public static var openAppWhenRun: Bool { false }

    @Parameter(title: "Design ID")
    var designID: String

    @Parameter(title: "State key")
    var stateKey: String

    @Parameter(title: "Kind")
    var kind: String

    @Parameter(title: "Amount")
    var amount: Double?

    @Parameter(title: "Number value")
    var numberValue: Double?

    @Parameter(title: "Bool value")
    var boolValue: Bool?

    @Parameter(title: "Text value")
    var textValue: String?

    @Parameter(title: "Value kind")
    var valueKind: String?

    public init(
        designID: String,
        stateKey: String,
        kind: String,
        amount: Double = 1,
        numberValue: Double = 0,
        boolValue: Bool = false,
        textValue: String = "",
        valueKind: String = "none"
    ) {
        self.designID = designID
        self.stateKey = stateKey
        self.kind = kind
        self.amount = amount
        self.numberValue = numberValue
        self.boolValue = boolValue
        self.textValue = textValue
        self.valueKind = valueKind
    }

    public init() {
        self.init(designID: "", stateKey: "", kind: "")
    }

    // WidgetKit redraws only the tapped widget when perform returns (seen on
    // device), so ask for the rest: the same design can sit on the Home Screen
    // in another size and on the Lock Screen.
    public func perform() async throws -> some IntentResult {
        let appGroup = Bundle.main.appGroupID
        guard !(await WidgetAccessRule.current(appGroup: appGroup)).isPaused,
              let store = WidgetStateStore(appGroup: appGroup) else {
            return .result()
        }
        perform(store: store, now: .now)
        await WidgetBridge.reloadCopies(of: designID)
        await MainActor.run { NotificationCenter.default.post(name: .sillWidgetStateDidChange, object: designID) }
        return .result()
    }

    /// Test seam: validates the intent parameters at the boundary, then
    /// applies the action to `store`. Any invalid parameter returns without
    /// touching the store, so a malformed design cannot create state.
    func perform(store: WidgetStateStore, now: Date) {
        guard !designID.isEmpty else { return }
        guard InteractionAction.isValidStateKey(stateKey) else { return }
        guard let actionKind = InteractionActionKind(rawValue: kind) else { return }
        if let amount, !amount.isFinite { return }
        if let numberValue, !numberValue.isFinite { return }
        guard (textValue?.count ?? 0) <= 400 else { return }

        let value: InteractionValue?
        switch valueKind ?? "none" {
        case "number":
            guard let numberValue else { return }
            value = .number(numberValue)
        case "bool":
            value = .bool(boolValue ?? false)
        case "string":
            value = .string(textValue ?? "")
        default:
            value = nil
        }
        if actionKind == .set, value == nil { return }

        // Amount is passed through always; applying it already ignores it
        // for toggle and set.
        let action = InteractionAction(
            kind: actionKind,
            stateKey: stateKey,
            amount: amount,
            value: value
        )
        _ = try? store.update(id: designID, action: action, at: now)
    }
}
