import SharedStore
import SwiftUI
import UIKit
import WidgetCore

// The unsigned UI test host has no App Group entitlement. Its drafts and
// the renderer must share real files across launches, apart from user data.
func sillPhotoStore(appGroup: String?) -> AssetStore? {
    #if DEBUG
    if SillUITestOptions().enabled {
        return AssetStore(directory: URL.applicationSupportDirectory.appending(path: "sill-ui-tests"))
    }
    #endif
    return AssetStore(appGroup: appGroup)
}

/// Resolves design image refs (per-user photo asset ids, #48) from the App Group asset store. Nil (missing asset) lets WidgetView draw the design ground color.
func assetImageResolver(appGroup: String?) -> ImageResolver {
    let store = sillPhotoStore(appGroup: appGroup)
    return { id in
        guard let store, let data = store.readAsset(id: id), let image = UIImage(data: data) else { return nil }
        return Image(uiImage: image)
    }
}
