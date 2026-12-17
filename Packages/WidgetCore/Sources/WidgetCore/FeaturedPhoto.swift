import Foundation

// MARK: - Featured photo

extension WidgetDesign {
    /// All image-node ref ids across every layout (children, foreach child, overlay).
    /// Asset-node names are NOT included.
    public var referencedAssetIDs: Set<String> {
        var ids = Set<String>()
        for layout in layouts.values {
            layout.collectReferencedAssetIDs(into: &ids)
        }
        return ids
    }

    /// Returns a copy featuring assetID full-bleed behind each layout's content.
    ///
    /// Per layout: if the root is already a zstack whose first child is an
    /// image with a ref, that ref is replaced (re-featuring must not
    /// double-wrap). Otherwise the root is wrapped in a new zstack whose
    /// children are the new image node and the original root. The new root
    /// carries the original root's background modifier, so the ground color
    /// stays the widget background when the photo is missing; the original
    /// root copy has its background removed (other modifiers kept).
    public func featuringPhoto(assetID: String) -> WidgetDesign {
        var copy = self
        // Ground default: a root with no background of its own gets the
        // palette's "ground" as the new root background, but only when a
        // palette actually defines one. Without it the new root stays
        // background-less and a missing photo shows through.
        let groundBackground: Fill? =
            (palette?["ground"] != nil || paletteDark?["ground"] != nil)
            ? .color("ground") : nil
        copy.layouts = layouts.mapValues {
            $0.featuringPhoto(assetID: assetID, groundBackground: groundBackground)
        }
        return copy
    }
}

fileprivate extension Node {
    func collectReferencedAssetIDs(into ids: inout Set<String>) {
        switch self {
        case let .vstack(fields, _):
            for child in fields.children { child.collectReferencedAssetIDs(into: &ids) }
        case let .hstack(fields, _):
            for child in fields.children { child.collectReferencedAssetIDs(into: &ids) }
        case let .zstack(fields, _):
            for child in fields.children { child.collectReferencedAssetIDs(into: &ids) }
        case let .foreach(fields, _):
            fields.child.collectReferencedAssetIDs(into: &ids)
        case let .image(fields, _):
            if let ref = fields.ref { ids.insert(ref) }
        default:
            break
        }
        if let overlay = modifiers.overlay {
            overlay.collectReferencedAssetIDs(into: &ids)
        }
    }

    func featuringPhoto(assetID: String, groundBackground: Fill?) -> Node {
        if case let .zstack(fields, mods) = self {
            if let first = fields.children.first {
                if case let .image(imageFields, imageModifiers) = first {
                    if imageFields.ref != nil {
                        var children = fields.children
                        children[0] = .image(
                            ImageFields(
                                asset: nil, ref: assetID, contentMode: imageFields.contentMode
                            ),
                            imageModifiers
                        )
                        return .zstack(
                            ZStackFields(alignment: fields.alignment, children: children), mods
                        )
                    }
                }
            }
        }
        let imageNode = Node.image(
            ImageFields(ref: assetID, contentMode: .fill),
            Modifiers(frame: FrameValue(maxWidth: .infinity, maxHeight: .infinity))
        )
        return .zstack(
            ZStackFields(alignment: nil, children: [imageNode, withoutBackground]),
            Modifiers(background: modifiers.background ?? groundBackground)
        )
    }

    /// A copy of this node with its background modifier removed. Other
    /// modifiers (and the overlay) are kept.
    var withoutBackground: Node {
        switch self {
        case let .vstack(fields, original):
            var mods = original
            mods.background = nil
            return .vstack(fields, mods)
        case let .hstack(fields, original):
            var mods = original
            mods.background = nil
            return .hstack(fields, mods)
        case let .zstack(fields, original):
            var mods = original
            mods.background = nil
            return .zstack(fields, mods)
        case let .foreach(fields, original):
            var mods = original
            mods.background = nil
            return .foreach(fields, mods)
        case let .text(fields, original):
            var mods = original
            mods.background = nil
            return .text(fields, mods)
        case let .image(fields, original):
            var mods = original
            mods.background = nil
            return .image(fields, mods)
        case let .symbol(fields, original):
            var mods = original
            mods.background = nil
            return .symbol(fields, mods)
        case let .shape(fields, original):
            var mods = original
            mods.background = nil
            return .shape(fields, mods)
        case let .path(fields, original):
            var mods = original
            mods.background = nil
            return .path(fields, mods)
        case let .gradient(fields, original):
            var mods = original
            mods.background = nil
            return .gradient(fields, mods)
        case let .spacer(fields, original):
            var mods = original
            mods.background = nil
            return .spacer(fields, mods)
        case let .ring(fields, original):
            var mods = original
            mods.background = nil
            return .ring(fields, mods)
        case let .bars(fields, original):
            var mods = original
            mods.background = nil
            return .bars(fields, mods)
        case let .divider(fields, original):
            var mods = original
            mods.background = nil
            return .divider(fields, mods)
        case let .button(fields, original):
            var mods = original
            mods.background = nil
            return .button(fields, mods)
        case let .arc(fields, original):
            var mods = original
            mods.background = nil
            return .arc(fields, mods)
        case let .scene(fields, original):
            var mods = original
            mods.background = nil
            return .scene(fields, mods)
        }
    }
}
