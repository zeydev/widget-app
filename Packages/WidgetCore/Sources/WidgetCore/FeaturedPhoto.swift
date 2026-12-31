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

    /// The ref the generator writes for the picture attached to a request.
    public static let attachedRef = "attached"

    /// Returns a copy with the attached picture wherever the generator put
    /// it. A design that only borrowed its colors stays as it is.
    public func placingAttachment(assetID: String) -> WidgetDesign {
        guard referencedAssetIDs.contains(Self.attachedRef) else { return self }
        // ponytail: swapped in the JSON, so every kind of node is covered.
        // Quotes inside a text value are escaped there and never match.
        guard let data = try? JSONEncoder().encode(self),
              let copy = try? JSONDecoder().decode(
                  WidgetDesign.self,
                  from: Data(String(decoding: data, as: UTF8.self).replacingOccurrences(
                      of: "\"ref\":\"\(Self.attachedRef)\"", with: "\"ref\":\"\(assetID)\""
                  ).utf8)
              )
        else { return self }
        return copy
    }

    /// Returns a copy whose first image ref in each layout is replaced by
    /// `assetID`, for designs carrying a `photos` binding. The generator
    /// emits a placeholder ref (for example `photo`); the live render
    /// swaps it for the snapshot's asset. A layout with no image node is
    /// left untouched (the widget then simply has no photo, and the
    /// placeholder ground shows through honestly).
    public func featuringPhotoData(assetID: String) -> WidgetDesign {
        // Without the binding the picture is one the user attached, and a
        // library photo left over from an earlier version may not replace it.
        guard bindings?.photos != nil else { return self }
        var copy = self
        copy.layouts = layouts.mapValues { $0.replacingFirstImageRef(with: assetID) }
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

    /// Replaces the first image node's ref (depth-first, overlay
    /// included) with `assetID`. Returns self unchanged when the layout
    /// has no image node with a ref.
    func replacingFirstImageRef(with assetID: String) -> Node {
        switch self {
        case let .vstack(fields, mods):
            var replaced = false
            let children = fields.children.map { child in
                if replaced { return child }
                let next = child.replacingFirstImageRefOnce(with: assetID, into: &replaced)
                return next
            }
            let overlay = mods.overlay.flatMap {
                replaced ? $0 : $0.replacingFirstImageRef(with: assetID)
            }
            if replaced {
                var nextMods = mods
                nextMods.overlay = overlay
                return .vstack(VStackFields(spacing: fields.spacing, alignment: fields.alignment, children: children), nextMods)
            }
            return self
        case let .hstack(fields, mods):
            var replaced = false
            let children = fields.children.map { child in
                if replaced { return child }
                return child.replacingFirstImageRefOnce(with: assetID, into: &replaced)
            }
            let overlay = mods.overlay.flatMap {
                replaced ? $0 : $0.replacingFirstImageRef(with: assetID)
            }
            if replaced {
                var nextMods = mods
                nextMods.overlay = overlay
                return .hstack(HStackFields(spacing: fields.spacing, alignment: fields.alignment, children: children), nextMods)
            }
            return self
        case let .zstack(fields, mods):
            var replaced = false
            let children = fields.children.map { child in
                if replaced { return child }
                return child.replacingFirstImageRefOnce(with: assetID, into: &replaced)
            }
            let overlay = mods.overlay.flatMap {
                replaced ? $0 : $0.replacingFirstImageRef(with: assetID)
            }
            if replaced {
                var nextMods = mods
                nextMods.overlay = overlay
                return .zstack(ZStackFields(alignment: fields.alignment, children: children), nextMods)
            }
            return self
        case let .foreach(fields, mods):
            var replaced = false
            let child = fields.child.replacingFirstImageRefOnce(with: assetID, into: &replaced)
            let overlay = mods.overlay.flatMap {
                replaced ? $0 : $0.replacingFirstImageRef(with: assetID)
            }
            if replaced || overlay != mods.overlay {
                var nextMods = mods
                nextMods.overlay = overlay
                return .foreach(ForeachFields(items: fields.items, child: child), nextMods)
            }
            return self
        case let .image(fields, mods):
            if fields.ref != nil {
                return .image(
                    ImageFields(asset: nil, ref: assetID, contentMode: fields.contentMode),
                    mods
                )
            }
            return self
        default:
            if let overlay = modifiers.overlay {
                let nextOverlay = overlay.replacingFirstImageRef(with: assetID)
                if nextOverlay != overlay {
                    var nextMods = modifiers
                    nextMods.overlay = nextOverlay
                    return withModifiers(nextMods)
                }
            }
            return self
        }
    }

    private func replacingFirstImageRefOnce(with assetID: String, into replaced: inout Bool) -> Node {
        let next = replacingFirstImageRef(with: assetID)
        if next != self { replaced = true }
        return next
    }

    private func withModifiers(_ mods: Modifiers) -> Node {
        switch self {
        case let .vstack(fields, _): .vstack(fields, mods)
        case let .hstack(fields, _): .hstack(fields, mods)
        case let .zstack(fields, _): .zstack(fields, mods)
        case let .foreach(fields, _): .foreach(fields, mods)
        case let .text(fields, _): .text(fields, mods)
        case let .image(fields, _): .image(fields, mods)
        case let .symbol(fields, _): .symbol(fields, mods)
        case let .shape(fields, _): .shape(fields, mods)
        case let .path(fields, _): .path(fields, mods)
        case let .gradient(fields, _): .gradient(fields, mods)
        case let .spacer(fields, _): .spacer(fields, mods)
        case let .ring(fields, _): .ring(fields, mods)
        case let .meter(fields, _): .meter(fields, mods)
        case let .bars(fields, _): .bars(fields, mods)
        case let .divider(fields, _): .divider(fields, mods)
        case let .button(fields, _): .button(fields, mods)
        case let .arc(fields, _): .arc(fields, mods)
        case let .scene(fields, _): .scene(fields, mods)
        }
    }
}

extension Node {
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
        case let .meter(fields, original):
            var mods = original
            mods.background = nil
            return .meter(fields, mods)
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
