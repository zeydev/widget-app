import Foundation

// The picture drawn behind a widget: a strict subset of SVG. The rules mirror
// lang/art.ts. Anything outside them gives nil, and the widget then shows its
// plain background. Foundation only, so it also compiles and tests on Linux.

struct ArtMatrix: Equatable, Sendable {
    var a = 1.0, b = 0.0, c = 0.0, d = 1.0, tx = 0.0, ty = 0.0

    /// This transform first, then `other`.
    func then(_ o: ArtMatrix) -> ArtMatrix {
        ArtMatrix(
            a: a * o.a + b * o.c, b: a * o.b + b * o.d,
            c: c * o.a + d * o.c, d: c * o.b + d * o.d,
            tx: tx * o.a + ty * o.c + o.tx, ty: tx * o.b + ty * o.d + o.ty
        )
    }
}

enum ArtSegment: Equatable, Sendable {
    case move(Double, Double)
    case line(Double, Double)
    case cubic(Double, Double, Double, Double, Double, Double)
    case close
}

enum ArtPaint: Equatable, Sendable {
    case none
    case color(UInt32)
    case gradient(String)
}

struct ArtStyle: Equatable, Sendable {
    enum Cap: String, Sendable { case butt, round, square }
    enum Join: String, Sendable { case miter, round, bevel }

    var fill = ArtPaint.color(0)
    var fillOpacity = 1.0
    var evenOdd = false
    var stroke = ArtPaint.none
    var strokeWidth = 1.0
    var strokeOpacity = 1.0
    var cap = Cap.butt
    var join = Join.miter
}

struct ArtShape: Equatable, Sendable {
    var segments: [ArtSegment]
    var style: ArtStyle
    var opacity = 1.0
    var transform = ArtMatrix()
    var clip: String?
}

struct ArtGroup: Equatable, Sendable {
    var items: [ArtItem] = []
    var opacity = 1.0
    var transform = ArtMatrix()
    var clip: String?
}

indirect enum ArtItem: Equatable, Sendable {
    case shape(ArtShape)
    case group(ArtGroup)
}

struct ArtGradient: Equatable, Sendable {
    struct Stop: Equatable, Sendable { var offset: Double; var color: UInt32; var opacity: Double }
    var isRadial: Bool
    var stops: [Stop] = []
    /// Coordinates are in the drawing, not in the shape's own box.
    var userSpace = false
    var x1 = 0.0, y1 = 0.0, x2 = 1.0, y2 = 0.0
    var cx = 0.5, cy = 0.5, r = 0.5
    var transform = ArtMatrix()
}

struct ArtScene: Equatable, Sendable {
    static let maxCharacters = 16_000
    static let maxShapes = 140
    static let maxDepth = 12

    private(set) var width = 0.0
    private(set) var height = 0.0
    private(set) var items: [ArtItem] = []
    private(set) var gradients: [String: ArtGradient] = [:]
    private(set) var clips: [String: [ArtShape]] = [:]

    init?(svg: String) {
        guard svg.utf8.count <= Self.maxCharacters, let tags = ArtTag.all(in: Array(svg.utf8)) else { return nil }
        var reader = ArtReader(tags: tags)
        guard reader.read() else { return nil }
        width = reader.width
        height = reader.height
        items = reader.items
        gradients = reader.gradients
        clips = reader.clips
    }

    /// The colour of the first shape, which is the backdrop of the drawing.
    var ground: RGBA? {
        func rgba(_ hex: UInt32, _ alpha: Double) -> RGBA {
            RGBA(
                red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
                blue: Double(hex & 0xFF) / 255, alpha: alpha
            )
        }
        var next = items.first
        while case let .group(group)? = next { next = group.items.first }
        guard case let .shape(shape)? = next else { return nil }
        switch shape.style.fill {
        case .none: return nil
        case let .color(hex): return rgba(hex, shape.style.fillOpacity)
        case let .gradient(id): return RGBA.average(gradients[id]?.stops.map { rgba($0.color, $0.opacity) } ?? [])
        }
    }
}

// MARK: - Tags

struct ArtTag {
    var name: String
    var attributes: [String: String]
    var isClosing: Bool
    var closesItself: Bool

    /// Nil when there is anything between or inside the tags that is not a plain tag.
    static func all(in text: [UInt8]) -> [ArtTag]? {
        var tags: [ArtTag] = [], i = 0
        func isSpace(_ c: UInt8) -> Bool { c == 32 || c == 9 || c == 10 || c == 13 }
        func isName(_ c: UInt8) -> Bool {
            (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || (c >= 48 && c <= 57) || c == 45 || c == 95
        }
        while i < text.count {
            if isSpace(text[i]) { i += 1; continue }
            guard text[i] == UInt8(ascii: "<") else { return nil }
            i += 1
            var tag = ArtTag(name: "", attributes: [:], isClosing: false, closesItself: false)
            if i < text.count, text[i] == UInt8(ascii: "/") { tag.isClosing = true; i += 1 }
            let start = i
            while i < text.count, isName(text[i]) { i += 1 }
            guard i > start else { return nil }
            tag.name = String(decoding: text[start..<i], as: UTF8.self)
            while true {
                while i < text.count, isSpace(text[i]) { i += 1 }
                guard i < text.count else { return nil }
                if text[i] == UInt8(ascii: ">") { i += 1; break }
                if text[i] == UInt8(ascii: "/") {
                    guard i + 1 < text.count, text[i + 1] == UInt8(ascii: ">"), !tag.isClosing else { return nil }
                    tag.closesItself = true
                    i += 2
                    break
                }
                let key = i
                while i < text.count, isName(text[i]) { i += 1 }
                guard i > key, i + 1 < text.count, text[i] == UInt8(ascii: "="), text[i + 1] == UInt8(ascii: "\"") else { return nil }
                let name = String(decoding: text[key..<i], as: UTF8.self)
                i += 2
                let value = i
                while i < text.count, text[i] != UInt8(ascii: "\"") {
                    if text[i] == UInt8(ascii: "<") || text[i] == UInt8(ascii: "&") { return nil }
                    i += 1
                }
                guard i < text.count, tag.attributes[name] == nil else { return nil }
                tag.attributes[name] = String(decoding: text[value..<i], as: UTF8.self)
                i += 1
            }
            if tag.isClosing, !tag.attributes.isEmpty { return nil }
            tags.append(tag)
        }
        return tags
    }
}

// MARK: - Reading

private struct ArtReader {
    let tags: [ArtTag]
    var at = 0
    var width = 0.0, height = 0.0
    var items: [ArtItem] = []
    var gradients: [String: ArtGradient] = [:]
    var clips: [String: [ArtShape]] = [:]
    var shapes = 0
    var used: Set<String> = []

    init(tags: [ArtTag]) { self.tags = tags }

    mutating func read() -> Bool {
        guard let root = tags.first, root.name == "svg", !root.isClosing, !root.closesItself,
              let box = root.attributes["viewBox"].flatMap(Self.numbers), box.count == 4,
              box[0] == 0, box[1] == 0, box[2] > 0, box[3] > 0 else { return false }
        width = box[2]
        height = box[3]
        at = 1
        guard let found = children(of: "svg", style: ArtStyle(), depth: 1), at == tags.count else { return false }
        items = found
        return used.allSatisfy { gradients[$0] != nil || clips[$0] != nil }
    }

    /// Everything up to the closing tag, which is passed.
    mutating func children(of parent: String, style: ArtStyle, depth: Int) -> [ArtItem]? {
        guard depth <= ArtScene.maxDepth else { return nil }
        var found: [ArtItem] = []
        while at < tags.count {
            let tag = tags[at]
            at += 1
            if tag.isClosing { return tag.name == parent ? found : nil }
            switch tag.name {
            case "g":
                guard let own = inherit(style, tag), let place = place(tag) else { return nil }
                var group = ArtGroup(opacity: place.opacity, transform: place.transform, clip: place.clip)
                if !tag.closesItself {
                    guard let inside = children(of: "g", style: own, depth: depth + 1) else { return nil }
                    group.items = inside
                }
                found.append(.group(group))
            case "defs":
                // A shape in here is never drawn by itself.
                if !tag.closesItself, children(of: "defs", style: style, depth: depth + 1) == nil { return nil }
            case "clipPath":
                guard let id = tag.attributes["id"], !tag.closesItself,
                      let inside = children(of: "clipPath", style: ArtStyle(), depth: depth + 1) else { return nil }
                var outline: [ArtShape] = []
                for item in inside {
                    guard case let .shape(shape) = item else { return nil }
                    outline.append(shape)
                }
                clips[id] = outline
            case "linearGradient", "radialGradient":
                guard let id = tag.attributes["id"], let gradient = gradient(tag) else { return nil }
                gradients[id] = gradient
            default:
                guard let segments = Self.outline(tag), let own = inherit(style, tag), let place = place(tag) else { return nil }
                shapes += 1
                guard shapes <= ArtScene.maxShapes else { return nil }
                if !tag.closesItself {
                    guard at < tags.count, tags[at].isClosing, tags[at].name == tag.name else { return nil }
                    at += 1
                }
                found.append(.shape(ArtShape(
                    segments: segments, style: own, opacity: place.opacity, transform: place.transform, clip: place.clip
                )))
            }
        }
        return nil
    }

    mutating func gradient(_ tag: ArtTag) -> ArtGradient? {
        var out = ArtGradient(isRadial: tag.name == "radialGradient")
        switch tag.attributes["gradientUnits"] {
        case nil, "objectBoundingBox": break
        case "userSpaceOnUse": out.userSpace = true
        default: return nil
        }
        for (name, path) in [
            ("x1", \ArtGradient.x1), ("y1", \.y1), ("x2", \.x2), ("y2", \.y2), ("cx", \.cx), ("cy", \.cy), ("r", \.r),
        ] as [(String, WritableKeyPath<ArtGradient, Double>)] {
            guard let text = tag.attributes[name] else { continue }
            guard let value = Self.share(text) else { return nil }
            out[keyPath: path] = value
        }
        if let text = tag.attributes["gradientTransform"] {
            guard let matrix = Self.matrix(text) else { return nil }
            out.transform = matrix
        }
        guard !tag.closesItself else { return nil }
        while at < tags.count {
            let stop = tags[at]
            at += 1
            if stop.isClosing {
                if stop.name == "stop" { continue }
                return stop.name == tag.name && !out.stops.isEmpty ? out : nil
            }
            guard stop.name == "stop", let offset = Self.share(stop.attributes["offset"] ?? "0"),
                  let color = Self.color(stop.attributes["stop-color"] ?? "#000000"),
                  let opacity = Self.share(stop.attributes["stop-opacity"] ?? "1") else { return nil }
            // Stops never run backwards, as in SVG.
            let floor = out.stops.last?.offset ?? 0
            out.stops.append(.init(offset: min(1, max(floor, offset)), color: color, opacity: min(1, max(0, opacity))))
        }
        return nil
    }

    mutating func inherit(_ parent: ArtStyle, _ tag: ArtTag) -> ArtStyle? {
        var style = parent
        for (name, text) in tag.attributes {
            switch name {
            case "fill": guard let paint = paint(text) else { return nil }; style.fill = paint
            case "stroke": guard let paint = paint(text) else { return nil }; style.stroke = paint
            case "fill-opacity": guard let value = Self.share(text) else { return nil }; style.fillOpacity = min(1, max(0, value))
            case "stroke-opacity": guard let value = Self.share(text) else { return nil }; style.strokeOpacity = min(1, max(0, value))
            case "stroke-width": guard let value = Self.number(text), value >= 0 else { return nil }; style.strokeWidth = value
            case "fill-rule", "clip-rule": style.evenOdd = text == "evenodd"
            case "stroke-linecap": guard let cap = ArtStyle.Cap(rawValue: text) else { return nil }; style.cap = cap
            case "stroke-linejoin": guard let join = ArtStyle.Join(rawValue: text) else { return nil }; style.join = join
            default: break
            }
        }
        return style
    }

    mutating func place(_ tag: ArtTag) -> (opacity: Double, transform: ArtMatrix, clip: String?)? {
        guard let opacity = Self.share(tag.attributes["opacity"] ?? "1"),
              let transform = tag.attributes["transform"].map(Self.matrix) ?? .some(ArtMatrix()) else { return nil }
        var clip: String?
        if let text = tag.attributes["clip-path"], text != "none" {
            guard let id = Self.reference(text) else { return nil }
            used.insert(id)
            clip = id
        }
        return (min(1, max(0, opacity)), transform, clip)
    }

    mutating func paint(_ text: String) -> ArtPaint? {
        if text == "none" { return ArtPaint.none }
        if let color = Self.color(text) { return .color(color) }
        guard let id = Self.reference(text) else { return nil }
        used.insert(id)
        return .gradient(id)
    }

    // MARK: Values

    static func reference(_ text: String) -> String? {
        guard text.hasPrefix("url(#"), text.hasSuffix(")"), text.count > 6 else { return nil }
        return String(text.dropFirst(5).dropLast())
    }

    static func color(_ text: String) -> UInt32? {
        guard text.utf8.count == 7, text.hasPrefix("#"), text.dropFirst().allSatisfy(\.isHexDigit) else { return nil }
        return UInt32(text.dropFirst(), radix: 16)
    }

    static func number(_ text: String) -> Double? {
        guard let all = numbers(text), all.count == 1 else { return nil }
        return all[0]
    }

    /// A number, or a percentage as a part of one.
    static func share(_ text: String) -> Double? {
        text.hasSuffix("%") ? number(String(text.dropLast())).map { $0 / 100 } : number(text)
    }

    static func numbers(_ text: String) -> [Double]? {
        var scanner = ArtScanner(text)
        var out: [Double] = []
        while !scanner.isAtEnd {
            guard let value = scanner.number() else { return nil }
            out.append(value)
        }
        return out
    }

    static func matrix(_ text: String) -> ArtMatrix? {
        var out = ArtMatrix()
        var rest = Substring(text)
        while true {
            rest = rest.drop { $0 == " " || $0 == "," || $0 == "\n" || $0 == "\t" }
            if rest.isEmpty { return out }
            guard let open = rest.firstIndex(of: "("), let close = rest.firstIndex(of: ")"), open < close,
                  let v = numbers(String(rest[rest.index(after: open)..<close])) else { return nil }
            var next = ArtMatrix()
            switch (rest[..<open].trimmingCharacters(in: .whitespaces), v.count) {
            case ("translate", 1): next.tx = v[0]
            case ("translate", 2): next.tx = v[0]; next.ty = v[1]
            case ("scale", 1): next.a = v[0]; next.d = v[0]
            case ("scale", 2): next.a = v[0]; next.d = v[1]
            case ("rotate", 1), ("rotate", 3):
                let turn = v[0] * .pi / 180
                let spin = ArtMatrix(a: cos(turn), b: sin(turn), c: -sin(turn), d: cos(turn))
                let x = v.count == 3 ? v[1] : 0, y = v.count == 3 ? v[2] : 0
                next = ArtMatrix(tx: -x, ty: -y).then(spin).then(ArtMatrix(tx: x, ty: y))
            case ("skewX", 1): next.c = tan(v[0] * .pi / 180)
            case ("skewY", 1): next.b = tan(v[0] * .pi / 180)
            case ("matrix", 6): next = ArtMatrix(a: v[0], b: v[1], c: v[2], d: v[3], tx: v[4], ty: v[5])
            default: return nil
            }
            // The last one written is the first one applied.
            out = next.then(out)
            rest = rest[rest.index(after: close)...]
        }
    }

    // MARK: Outlines

    static func outline(_ tag: ArtTag) -> [ArtSegment]? {
        var bad = false
        func value(_ name: String, _ fallback: Double = 0) -> Double {
            guard let text = tag.attributes[name] else { return fallback }
            guard let number = number(text) else { bad = true; return 0 }
            return number
        }
        var out: [ArtSegment]
        switch tag.name {
        case "path":
            guard let path = path(tag.attributes["d"] ?? "") else { return nil }
            out = path
        case "circle":
            out = ellipse(value("cx"), value("cy"), value("r"), value("r"))
        case "ellipse":
            out = ellipse(value("cx"), value("cy"), value("rx"), value("ry"))
        case "line":
            out = [.move(value("x1"), value("y1")), .line(value("x2"), value("y2"))]
        case "rect":
            let x = value("x"), y = value("y"), w = value("width"), h = value("height")
            var rx = value("rx", -1), ry = value("ry", -1)
            if rx < 0 { rx = max(0, ry) }
            if ry < 0 { ry = rx }
            rx = min(rx, w / 2)
            ry = min(ry, h / 2)
            if w <= 0 || h <= 0 { out = []; break }
            if rx <= 0 || ry <= 0 {
                out = [.move(x, y), .line(x + w, y), .line(x + w, y + h), .line(x, y + h), .close]
                break
            }
            let k = 0.5522847498, kx = rx * (1 - k), ky = ry * (1 - k)
            out = [
                .move(x + rx, y), .line(x + w - rx, y),
                .cubic(x + w - kx, y, x + w, y + ky, x + w, y + ry), .line(x + w, y + h - ry),
                .cubic(x + w, y + h - ky, x + w - kx, y + h, x + w - rx, y + h), .line(x + rx, y + h),
                .cubic(x + kx, y + h, x, y + h - ky, x, y + h - ry), .line(x, y + ry),
                .cubic(x, y + ky, x + kx, y, x + rx, y), .close,
            ]
        case "polygon", "polyline":
            guard let p = numbers(tag.attributes["points"] ?? ""), p.count % 2 == 0 else { return nil }
            out = stride(from: 0, to: p.count, by: 2).map { $0 == 0 ? .move(p[0], p[1]) : .line(p[$0], p[$0 + 1]) }
            if tag.name == "polygon", !out.isEmpty { out.append(.close) }
        default:
            return nil
        }
        return bad ? nil : out
    }

    static func ellipse(_ cx: Double, _ cy: Double, _ rx: Double, _ ry: Double) -> [ArtSegment] {
        guard rx > 0, ry > 0 else { return [] }
        let kx = rx * 0.5522847498, ky = ry * 0.5522847498
        return [
            .move(cx + rx, cy),
            .cubic(cx + rx, cy + ky, cx + kx, cy + ry, cx, cy + ry),
            .cubic(cx - kx, cy + ry, cx - rx, cy + ky, cx - rx, cy),
            .cubic(cx - rx, cy - ky, cx - kx, cy - ry, cx, cy - ry),
            .cubic(cx + kx, cy - ry, cx + rx, cy - ky, cx + rx, cy), .close,
        ]
    }

    static func path(_ text: String) -> [ArtSegment]? {
        var scanner = ArtScanner(text)
        var out: [ArtSegment] = []
        var x = 0.0, y = 0.0, startX = 0.0, startY = 0.0
        // The last control point, for the short curves that continue it.
        var controlX = 0.0, controlY = 0.0, last: Character = " "
        while !scanner.isAtEnd {
            guard var command = scanner.letter() else { return nil }
            guard !out.isEmpty || command == "M" || command == "m" else { return nil }
            repeat {
                let relative = command.isLowercase
                let ox = relative ? x : 0, oy = relative ? y : 0
                let kind = Character(command.uppercased())
                var v: [Double] = []
                let count = ["M": 2, "L": 2, "T": 2, "H": 1, "V": 1, "C": 6, "S": 4, "Q": 4, "A": 7, "Z": 0][kind]
                guard let count else { return nil }
                for i in 0..<count {
                    guard let n = kind == "A" && (i == 3 || i == 4) ? scanner.flag() : scanner.number() else { return nil }
                    v.append(n)
                }
                switch kind {
                case "M":
                    x = ox + v[0]; y = oy + v[1]
                    startX = x; startY = y
                    out.append(.move(x, y))
                    // More pairs after a move are lines.
                    command = relative ? "l" : "L"
                case "L": x = ox + v[0]; y = oy + v[1]; out.append(.line(x, y))
                case "H": x = ox + v[0]; out.append(.line(x, y))
                case "V": y = oy + v[0]; out.append(.line(x, y))
                case "C", "S":
                    let smooth = kind == "S", o = smooth ? 0 : 2
                    let mirrors = last == "C" || last == "S"
                    let ax = smooth ? (mirrors ? 2 * x - controlX : x) : ox + v[0]
                    let ay = smooth ? (mirrors ? 2 * y - controlY : y) : oy + v[1]
                    controlX = ox + v[o]; controlY = oy + v[o + 1]
                    x = ox + v[o + 2]; y = oy + v[o + 3]
                    out.append(.cubic(ax, ay, controlX, controlY, x, y))
                case "Q", "T":
                    let mirrors = last == "Q" || last == "T"
                    if kind == "Q" { controlX = ox + v[0]; controlY = oy + v[1] }
                    else { controlX = mirrors ? 2 * x - controlX : x; controlY = mirrors ? 2 * y - controlY : y }
                    let ex = ox + v[count - 2], ey = oy + v[count - 1]
                    out.append(.cubic(
                        x + 2 / 3 * (controlX - x), y + 2 / 3 * (controlY - y),
                        ex + 2 / 3 * (controlX - ex), ey + 2 / 3 * (controlY - ey), ex, ey
                    ))
                    x = ex; y = ey
                case "A":
                    let ex = ox + v[5], ey = oy + v[6]
                    out += arc(x, y, v[0], v[1], v[2], v[3] != 0, v[4] != 0, ex, ey)
                    x = ex; y = ey
                default:
                    x = startX; y = startY
                    out.append(.close)
                }
                last = kind
                if kind == "Z" { break }
            } while scanner.hasNumber
        }
        return out
    }

    /// An elliptical arc as curves, by the conversion in the SVG specification.
    static func arc(
        _ x1: Double, _ y1: Double, _ rx0: Double, _ ry0: Double, _ degrees: Double,
        _ large: Bool, _ sweep: Bool, _ x2: Double, _ y2: Double
    ) -> [ArtSegment] {
        var rx = abs(rx0), ry = abs(ry0)
        if x1 == x2, y1 == y2 { return [] }
        if rx == 0 || ry == 0 { return [.line(x2, y2)] }
        let turn = degrees * .pi / 180, cosT = cos(turn), sinT = sin(turn)
        let dx = (x1 - x2) / 2, dy = (y1 - y2) / 2
        let px = cosT * dx + sinT * dy, py = -sinT * dx + cosT * dy
        let grow = px * px / (rx * rx) + py * py / (ry * ry)
        if grow > 1 { rx *= grow.squareRoot(); ry *= grow.squareRoot() }
        let under = rx * rx * py * py + ry * ry * px * px
        let over = max(0, rx * rx * ry * ry - under)
        let k = (large == sweep ? -1.0 : 1.0) * (under == 0 ? 0 : (over / under).squareRoot())
        let mx = k * rx * py / ry, my = -k * ry * px / rx
        let cx = cosT * mx - sinT * my + (x1 + x2) / 2, cy = sinT * mx + cosT * my + (y1 + y2) / 2
        let start = atan2((py - my) / ry, (px - mx) / rx)
        var sweepBy = atan2((-py - my) / ry, (-px - mx) / rx) - start
        if sweep, sweepBy < 0 { sweepBy += 2 * .pi }
        if !sweep, sweepBy > 0 { sweepBy -= 2 * .pi }
        let parts = max(1, Int((abs(sweepBy) / (.pi / 2) - 1e-9).rounded(.up)))
        let step = sweepBy / Double(parts), t = 4 / 3 * tan(step / 4)
        func point(_ u: Double, _ v: Double) -> (Double, Double) {
            (cx + rx * u * cosT - ry * v * sinT, cy + rx * u * sinT + ry * v * cosT)
        }
        return (0..<parts).map { i in
            let a = start + Double(i) * step, b = a + step
            let c1 = point(cos(a) - t * sin(a), sin(a) + t * cos(a))
            let c2 = point(cos(b) + t * sin(b), sin(b) - t * cos(b))
            let end = i == parts - 1 ? (x2, y2) : point(cos(b), sin(b))
            return .cubic(c1.0, c1.1, c2.0, c2.1, end.0, end.1)
        }
    }
}

/// Reads numbers the compact way SVG writes them, such as `1.5-2.5.5`.
struct ArtScanner {
    private let text: [UInt8]
    private var i = 0

    init(_ string: String) {
        text = Array(string.utf8)
        skip()
    }

    var isAtEnd: Bool { i >= text.count }

    var hasNumber: Bool {
        guard i < text.count else { return false }
        return isDigit(text[i]) || text[i] == 45 || text[i] == 43 || text[i] == 46
    }

    private func isDigit(_ c: UInt8) -> Bool { c >= 48 && c <= 57 }

    private mutating func skip() {
        while i < text.count, [32, 9, 10, 13, 44].contains(text[i]) { i += 1 }
    }

    mutating func letter() -> Character? {
        guard i < text.count, (65...90).contains(text[i]) || (97...122).contains(text[i]) else { return nil }
        defer { i += 1; skip() }
        return Character(UnicodeScalar(text[i]))
    }

    mutating func flag() -> Double? {
        guard i < text.count, text[i] == 48 || text[i] == 49 else { return nil }
        defer { i += 1; skip() }
        return text[i] == 49 ? 1 : 0
    }

    mutating func number() -> Double? {
        let start = i
        if i < text.count, text[i] == 45 || text[i] == 43 { i += 1 }
        var digits = 0
        while i < text.count, isDigit(text[i]) { i += 1; digits += 1 }
        if i < text.count, text[i] == 46 {
            i += 1
            while i < text.count, isDigit(text[i]) { i += 1; digits += 1 }
        }
        guard digits > 0 else { return nil }
        if i + 1 < text.count, text[i] == 101 || text[i] == 69,
           isDigit(text[i + 1]) || (i + 2 < text.count && [43, 45].contains(text[i + 1]) && isDigit(text[i + 2])) {
            i += 2
            while i < text.count, isDigit(text[i]) { i += 1 }
        }
        guard let value = Double(String(decoding: text[start..<i], as: UTF8.self)), abs(value) < 1e6 else { return nil }
        skip()
        return value
    }
}
