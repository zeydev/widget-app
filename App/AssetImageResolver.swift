import SharedStore
import SwiftUI
import UIKit
import WidgetCore

/// Resolves design image refs (per-user photo asset ids, #48) from the App Group asset store. Nil (missing asset) lets WidgetView draw the design ground color.
func assetImageResolver(appGroup: String?) -> ImageResolver {
    let store = appGroup.flatMap { AssetStore(appGroup: $0) }
    return { id in
        guard let store, let data = store.readAsset(id: id), let image = UIImage(data: data) else { return nil }
        return Image(uiImage: image)
    }
}
