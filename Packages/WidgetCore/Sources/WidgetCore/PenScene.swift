import CoreGraphics
import Foundation

/// The steps pen.js hands over, ready to paint. Swift decides nothing about the
/// look: it only reads what the kit worked out. The format is in pen/README.md.
struct PenScene: Sendable {
    enum Paint: Sendable, Equatable {
        case none
        case color(UInt32, Double)
        /// Which gradient, and how strong.
        case gradient(Int, Double)
    }

    struct Stroke: Sendable {
        var width: CGFloat
        var cap: CGLineCap
        var join: CGLineJoin
        var miter: CGFloat
        var dash: [CGFloat]
        var phase: CGFloat
    }

    struct Outline: Sendable {
        var path: CGPath
        var evenOdd: Bool
    }

    struct Shape: Sendable {
        var outline: Outline
        var fill: Paint
        var stroke: Paint
        var pen: Stroke?
    }

    struct Words: Sendable, Equatable {
        /// The start of the baseline.
        var x: CGFloat
        var y: CGFloat
        var text: String
        var font: Int
        var paint: Paint
    }

    struct Group: Sendable {
        var transform: CGAffineTransform
        var opacity: Double
        var clip: Outline?
        var mask: [Item]?
        var items: [Item]
    }

    enum Item: Sendable {
        case shape(Shape)
        case words(Words)
        indirect case group(Group)
        /// Only inside masks: takes away what is below, or adds light to it.
        case blend(adds: Bool, [Item])
    }

    struct Gradient: Sendable {
        struct Stop: Sendable, Equatable {
            var at: Double
            var rgb: UInt32
            var alpha: Double
        }

        var isRadial: Bool
        /// Start and end, or centre and radius.
        var points: [CGFloat]
        var stops: [Stop]
        var transform: CGAffineTransform?
    }

    struct Face: Sendable, Hashable {
        var name: String
        var size: Double
        var weight: Double
        var tracking: Double
    }

    struct Tap: Sendable, Equatable {
        enum Action: Sendable, Equatable {
            case add(Double)
            case set(JSONValue)
            case toggle
        }

        var frame: CGRect
        var key: String
        var say: String
        var action: Action
    }

    /// A clock iOS counts itself.
    struct Live: Sendable, Equatable {
        enum Anchor: Int, Sendable { case start, middle, end }

        var x: CGFloat
        var y: CGFloat
        /// How it reads at the drawn moment.
        var text: String
        var font: Int
        var paint: Paint
        var anchor: Anchor
        var countsUp: Bool
        var moment: Date
    }

    var width: Double
    var height: Double
    /// The plain colour closest to the ground.
    var background: UInt32
    var ground: [Item]
    var items: [Item]
    var gradients: [Gradient]
    var faces: [Face]
    var taps: [Tap]
    var live: [Live]
    /// What VoiceOver reads.
    var say: [String]

    /// Nil when the text is not steps, for example the reason a drawing failed.
    init?(json: String) {
        guard let data = json.data(using: .utf8),
              let raw = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              raw["error"] == nil, let version = raw["v"] as? Int, version == 1,
              let width = Self.number(raw["w"]), let height = Self.number(raw["h"]), width > 0, height > 0
        else { return nil }
        self.width = width
        self.height = height
        background = Self.rgb(raw["bg"])
        ground = Self.items(raw["ground"], depth: 0)
        items = Self.items(raw["items"], depth: 0)
        gradients = (raw["grads"] as? [[Any]] ?? []).map(Self.gradient)
        faces = (raw["fonts"] as? [[Any]] ?? []).map { font in
            Face(
                name: font.first as? String ?? "plain", size: Self.number(font, 1) ?? 13,
                weight: Self.number(font, 2) ?? 400, tracking: Self.number(font, 3) ?? 0
            )
        }
        taps = (raw["taps"] as? [[Any]] ?? []).compactMap(Self.tap)
        live = (raw["live"] as? [[Any]] ?? []).compactMap(Self.live)
        if let say = raw["say"] as? [String] {
            self.say = say
        } else {
            say = (raw["words"] as? [[String: Any]] ?? []).compactMap { $0["s"] as? String }
        }
    }

    // MARK: Reading

    private static func number(_ value: Any?) -> Double? {
        (value as? NSNumber)?.doubleValue
    }

    private static func number(_ list: [Any], _ index: Int) -> Double? {
        index < list.count ? number(list[index]) : nil
    }

    private static func rgb(_ value: Any?) -> UInt32 {
        UInt32(max(0, min(0xFF_FFFF, number(value) ?? 0)))
    }

    private static func paint(_ value: Any?) -> Paint {
        guard let list = value as? [Any], let first = number(list, 0) else { return .none }
        let alpha = number(list, 1) ?? 1
        if first < 0 { return .gradient(Int(number(list, 2) ?? -1), alpha) }
        return .color(rgb(first), alpha)
    }

    private static func matrix(_ value: Any?) -> CGAffineTransform? {
        guard let list = value as? [Any], list.count == 6 else { return nil }
        let m = list.compactMap { number($0) }
        guard m.count == 6 else { return nil }
        return CGAffineTransform(a: m[0], b: m[1], c: m[2], d: m[3], tx: m[4], ty: m[5])
    }

    private static func gradient(_ list: [Any]) -> Gradient {
        Gradient(
            isRadial: number(list, 0) == 1,
            points: (list.count > 1 ? list[1] as? [Any] ?? [] : []).map { CGFloat(number($0) ?? 0) },
            stops: (list.count > 2 ? list[2] as? [[Any]] ?? [] : []).map { stop in
                Gradient.Stop(at: number(stop, 0) ?? 0, rgb: rgb(stop.count > 1 ? stop[1] : nil), alpha: number(stop, 2) ?? 1)
            },
            transform: list.count > 3 ? matrix(list[3]) : nil
        )
    }

    private static func stroke(_ value: Any?) -> Stroke? {
        guard let list = value as? [Any], let width = number(list, 0) else { return nil }
        let caps: [CGLineCap] = [.butt, .round, .square], joins: [CGLineJoin] = [.miter, .round, .bevel]
        return Stroke(
            width: CGFloat(width),
            cap: caps[max(0, min(2, Int(number(list, 1) ?? 0)))],
            join: joins[max(0, min(2, Int(number(list, 2) ?? 0)))],
            miter: CGFloat(number(list, 3) ?? 4),
            dash: (list.count > 4 ? list[4] as? [Any] ?? [] : []).map { CGFloat(number($0) ?? 0) },
            phase: CGFloat(number(list, 5) ?? 0)
        )
    }

    private static func outline(_ value: Any?) -> Outline? {
        guard let list = value as? [Any], let text = list.first as? String else { return nil }
        return Outline(path: path(text), evenOdd: number(list, 1) == 1)
    }

    private static func items(_ value: Any?, depth: Int) -> [Item] {
        // The kit's own limit is far lower. This only keeps a broken file from
        // running out of stack.
        guard depth < 64, let list = value as? [[Any]] else { return [] }
        return list.compactMap { raw in
            func at(_ index: Int) -> Any? { index < raw.count ? raw[index] : nil }
            func real(_ index: Int) -> CGFloat { CGFloat(number(raw, index) ?? 0) }
            switch raw.first as? String {
            case "p":
                guard let text = at(1) as? String else { return nil }
                return .shape(Shape(
                    outline: Outline(path: path(text), evenOdd: number(raw, 5) == 1),
                    fill: paint(at(2)), stroke: paint(at(3)), pen: stroke(at(4))
                ))
            case "o":
                let box = CGRect(x: real(1) - real(3), y: real(2) - real(4), width: real(3) * 2, height: real(4) * 2)
                return .shape(Shape(
                    outline: Outline(path: CGPath(ellipseIn: box, transform: nil), evenOdd: false),
                    fill: paint(at(5)), stroke: paint(at(6)), pen: stroke(at(7))
                ))
            case "t":
                guard let text = at(3) as? String else { return nil }
                return .words(Words(x: real(1), y: real(2), text: text, font: Int(real(4)), paint: paint(at(5))))
            case "g":
                return .group(Group(
                    transform: matrix(at(1)) ?? .identity, opacity: number(raw, 2) ?? 1, clip: outline(at(3)),
                    mask: at(4) is [[Any]] ? items(at(4), depth: depth + 1) : nil, items: items(at(5), depth: depth + 1)
                ))
            case "b":
                return .blend(adds: number(raw, 1) == 1, items(at(2), depth: depth + 1))
            default:
                return nil
            }
        }
    }

    private static func tap(_ list: [Any]) -> Tap? {
        guard list.count == 5, let what = list[4] as? [String: Any], let key = what["key"] as? String, let say = what["say"] as? String,
              let x = number(list, 0), let y = number(list, 1), let width = number(list, 2), let height = number(list, 3)
        else { return nil }
        let action: Tap.Action
        if let amount = number(what["add"]) {
            action = .add(amount)
        } else if what["toggle"] != nil {
            action = .toggle
        } else if let text = what["set"] as? String {
            action = .set(.string(text))
        } else if let number = what["set"] as? NSNumber {
            // JSONSerialization gives true and false as numbers of their own kind.
            action = .set(CFGetTypeID(number) == CFBooleanGetTypeID() ? .bool(number.boolValue) : .number(number.doubleValue))
        } else {
            return nil
        }
        return Tap(frame: CGRect(x: x, y: y, width: width, height: height), key: key, say: say, action: action)
    }

    private static func live(_ list: [Any]) -> Live? {
        guard list.count == 8, let x = number(list, 0), let y = number(list, 1), let text = list[2] as? String,
              let font = number(list, 3), let anchor = number(list, 5).flatMap({ Live.Anchor(rawValue: Int($0)) }),
              let up = number(list, 6), let moment = number(list, 7)
        else { return nil }
        return Live(
            x: CGFloat(x), y: CGFloat(y), text: text, font: Int(font), paint: paint(list[4]), anchor: anchor,
            countsUp: up == 1, moment: Date(timeIntervalSince1970: moment / 1000)
        )
    }

    /// Absolute M, L, C and Z with plain numbers, as steps.js writes them.
    static func path(_ text: String) -> CGPath {
        let path = CGMutablePath(), bytes = Array(text.utf8)
        var index = 0, command: UInt8 = 0
        var numbers: [CGFloat] = []

        func next() -> CGFloat? {
            while index < bytes.count, bytes[index] == 0x20 || bytes[index] == 0x2C { index += 1 }
            var sign = 1.0, value = 0.0, digits = 0
            let start = index
            if index < bytes.count, bytes[index] == 0x2D { sign = -1; index += 1 }
            while index < bytes.count, (0x30...0x39).contains(bytes[index]) {
                value = value * 10 + Double(bytes[index] - 0x30)
                digits += 1
                index += 1
            }
            if index < bytes.count, bytes[index] == 0x2E {
                index += 1
                var place = 0.1
                while index < bytes.count, (0x30...0x39).contains(bytes[index]) {
                    value += Double(bytes[index] - 0x30) * place
                    place /= 10
                    digits += 1
                    index += 1
                }
            }
            guard digits > 0 else { index = start; return nil }
            return CGFloat(sign * value)
        }

        while index < bytes.count {
            command = bytes[index]
            index += 1
            switch command {
            case UInt8(ascii: "Z"):
                if !path.isEmpty { path.closeSubpath() }
            case UInt8(ascii: "M"), UInt8(ascii: "L"), UInt8(ascii: "C"):
                numbers.removeAll(keepingCapacity: true)
                while let number = next() { numbers.append(number) }
                if command == UInt8(ascii: "C"), numbers.count == 6, !path.isEmpty {
                    path.addCurve(
                        to: CGPoint(x: numbers[4], y: numbers[5]),
                        control1: CGPoint(x: numbers[0], y: numbers[1]), control2: CGPoint(x: numbers[2], y: numbers[3])
                    )
                } else if command != UInt8(ascii: "C"), numbers.count == 2 {
                    let point = CGPoint(x: numbers[0], y: numbers[1])
                    if command == UInt8(ascii: "M") || path.isEmpty { path.move(to: point) } else { path.addLine(to: point) }
                }
            default:
                break
            }
        }
        return path
    }
}
