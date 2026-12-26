import SharedStore
import UIKit
import UniformTypeIdentifiers

/// Share-sheet receiver for the `feed` binding. Shares text or a web
/// URL into Sill and appends it to the newest feed-bound widget's
/// feed store, keyed `shared`. The widget destination is chosen by the
/// most recently published design that binds `feed`; without one the
/// share is a no-op (the extension cannot prompt here). This mirrors
/// the Shortcut path (`sill://feed/...`) for people who arrive from
/// the share sheet instead.
final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        loadSharedText { text in
            Task { @MainActor in await self.finish(text) }
        }
    }

    private func loadSharedText(completion: @escaping (String?) -> Void) {
        guard let item = extensionContext?.inputItems.first as? NSExtensionItem,
              let provider = item.attachments?.first
        else {
            completion(nil)
            return
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { value, _ in
                completion((value as? URL)?.absoluteString)
            }
        } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { value, _ in
                completion(value as? String)
            }
        } else {
            completion(nil)
        }
    }

    private func finish(_ sharedText: String?) async {
        defer { extensionContext?.completeRequest(returningItems: nil, completionHandler: nil) }
        guard let text = sharedText, !text.isEmpty,
              let appGroup = Bundle.main.object(forInfoDictionaryKey: "AppGroupID") as? String,
              (await WidgetAccessRule.current(appGroup: appGroup)).allowsDesign(at: .now),
              let store = FeedStore(appGroup: appGroup),
              let designStore = DesignStore(appGroup: appGroup),
              let index = designStore.readIndex()
        else { return }
        // Newest (most recently updated) feed-bound widget wins; the
        // index is name-sorted, so scan its designs for a feed binding.
        let target = index.designs
            .sorted { $0.updatedAt > $1.updatedAt }
            .first { summary in
                guard let json = designStore.readDesign(id: summary.id),
                      let data = try? JSONSerialization.jsonObject(with: json) as? [String: Any],
                      let bindings = data["bindings"] as? [String: Any]
                else { return false }
                return bindings["feed"] is [String: Any]
            }
        guard let target else { return }
        _ = try? store.append(id: target.id, key: "shared", value: .string(text), source: "share")
    }
}
