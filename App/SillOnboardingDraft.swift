import Foundation
import WidgetCore

/// The first widget while no plan has been started. It stays out of the
/// library, and so out of the widget gallery, until someone pays. On disk, so
/// reopening Sill finds it again.
struct SillOnboardingDraft: Codable, Equatable {
    var design: WidgetDesign
    var size: String
    var turns: [WidgetChatTurn]
    var changes: Int

    var widgetSize: WidgetSize { WidgetSize(rawValue: size) ?? .medium }

    private static var url: URL { URL.applicationSupportDirectory.appending(path: "onboarding-draft.json") }

    static func load() -> SillOnboardingDraft? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(SillOnboardingDraft.self, from: data)
    }

    func save() {
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try? JSONEncoder().encode(self).write(to: Self.url, options: .atomic)
    }

    static func clear() { try? FileManager.default.removeItem(at: url) }
}
