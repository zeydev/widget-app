import Foundation
import XCTest
@testable import WidgetCore

/// SplitMix64 generator with a distinct name, so it cannot collide with a
/// same-named generator defined in another file of this test module.
private struct DesignSeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

final class DesignFuzzTests: XCTestCase {
    private enum JSONPathStep: Equatable {
        case key(String)
        case index(Int)
    }

    // MARK: - Decoding helper

    private func decodeOrFail<T: Decodable>(
        _ type: T.Type, from data: Data, _ message: String,
        file: StaticString = #filePath, line: UInt = #line
    ) -> T? {
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            XCTFail("\(message): \(error)", file: file, line: line)
            return nil
        }
    }

    // MARK: - Random value helpers

    private func makeDouble(using rng: inout DesignSeededGenerator) -> Double {
        Double(rng.next() % 2000) / 100.0 - 10.0
    }

    private func makeDoubles(using rng: inout DesignSeededGenerator, count: Int) -> [Double] {
        var values: [Double] = []
        for _ in 0..<count {
            values.append(makeDouble(using: &rng))
        }
        return values
    }

    private func makeString(using rng: inout DesignSeededGenerator) -> String {
        "s\(rng.next() % 1000)"
    }

    private func pick<T>(_ values: [T], using rng: inout DesignSeededGenerator) -> T {
        values[Int(rng.next() % UInt64(values.count))]
    }

    private func pickOptional<T>(_ values: [T], using rng: inout DesignSeededGenerator) -> T? {
        if rng.next() % 4 == 0 {
            return nil
        }
        return pick(values, using: &rng)
    }

    private func makeJSONValue(
        using rng: inout DesignSeededGenerator, depth: Int, allowNull: Bool
    ) -> JSONValue {
        let roll = rng.next() % 6
        switch roll {
        case 0 where allowNull:
            return .null
        case 0, 1:
            let value = rng.next() % 2 == 0
            return .bool(value)
        case 2:
            let value = makeDouble(using: &rng)
            return .number(value)
        case 3:
            let value = makeString(using: &rng)
            return .string(value)
        case 4:
            if depth > 0 {
                var array: [JSONValue] = []
                let count = Int(rng.next() % 4)
                for _ in 0..<count {
                    array.append(makeJSONValue(using: &rng, depth: depth - 1, allowNull: true))
                }
                return .array(array)
            }
            let value = makeString(using: &rng)
            return .string(value)
        default:
            if depth > 0 {
                var object: [String: JSONValue] = [:]
                let count = Int(rng.next() % 4)
                for index in 0..<count {
                    let child = makeJSONValue(using: &rng, depth: depth - 1, allowNull: true)
                    object["k\(index)"] = child
                }
                return .object(object)
            }
            let value = makeDouble(using: &rng)
            return .number(value)
        }
    }

    // MARK: - Generated designs

    private func makeFont(using rng: inout DesignSeededGenerator) -> FontValue {
        let size = makeDouble(using: &rng)
        let weight = pickOptional(FontWeight.allCases, using: &rng)
        let design = pickOptional(FontDesign.allCases, using: &rng)
        return FontValue(size: size, weight: weight, design: design)
    }

    private func makeGradientFill(using rng: inout DesignSeededGenerator) -> GradientFill {
        var stops: [GradientStop] = []
        let stopCount = 1 + Int(rng.next() % 3)
        for _ in 0..<stopCount {
            let color = makeString(using: &rng)
            var at: Double? = nil
            if rng.next() % 3 != 0 {
                at = makeDouble(using: &rng)
            }
            stops.append(GradientStop(color: color, at: at))
        }
        if rng.next() % 2 == 0 {
            let angle = makeDouble(using: &rng)
            return .linear(stops: stops, angle: angle)
        }
        let centerX = makeDouble(using: &rng)
        let centerY = makeDouble(using: &rng)
        let center = UnitPoint(x: centerX, y: centerY)
        let radius = makeDouble(using: &rng)
        return .radial(stops: stops, center: center, radius: radius)
    }

    private func makeFill(using rng: inout DesignSeededGenerator) -> Fill {
        if rng.next() % 2 == 0 {
            let color = makeString(using: &rng)
            return .color(color)
        }
        let gradient = makeGradientFill(using: &rng)
        return .gradient(gradient)
    }

    private func makeModifiers(using rng: inout DesignSeededGenerator) -> Modifiers {
        var padding: PaddingValue? = nil
        if rng.next() % 3 == 0 {
            let top = makeDouble(using: &rng)
            padding = .edges(PaddingEdges(top: top))
        }
        var frame: FrameValue? = nil
        if rng.next() % 3 == 0 {
            let width = makeDouble(using: &rng)
            let alignment = pick(WidgetAlignment.allCases, using: &rng)
            frame = FrameValue(width: width, alignment: alignment)
        }
        var rotation: Double? = nil
        if rng.next() % 3 == 0 {
            rotation = makeDouble(using: &rng)
        }
        var opacity: Double? = nil
        if rng.next() % 3 == 0 {
            opacity = makeDouble(using: &rng)
        }
        var ifExpr: String? = nil
        if rng.next() % 4 == 0 {
            ifExpr = makeString(using: &rng)
        }
        return Modifiers(
            padding: padding, frame: frame, offset: nil, rotation: rotation,
            opacity: opacity, blur: nil, cornerRadius: nil, clip: nil,
            background: nil, overlay: nil, ifExpr: ifExpr
        )
    }

    private func makeTextNode(using rng: inout DesignSeededGenerator) -> Node {
        let value = makeString(using: &rng)
        let font = makeFont(using: &rng)
        let color = pickOptional(["red", "blue", "green"], using: &rng)
        var tracking: Double? = nil
        if rng.next() % 3 != 0 {
            tracking = makeDouble(using: &rng)
        }
        var lineLimit: Int? = nil
        if rng.next() % 3 != 0 {
            lineLimit = Int(rng.next() % 5)
        }
        let align = pickOptional(HorizontalAlign.allCases, using: &rng)
        var uppercase: Bool? = nil
        if rng.next() % 3 != 0 {
            uppercase = rng.next() % 2 == 0
        }
        let modifiers = makeModifiers(using: &rng)
        return .text(
            TextFields(
                value: value, font: font, color: color, tracking: tracking,
                lineLimit: lineLimit, align: align, uppercase: uppercase
            ),
            modifiers
        )
    }

    private func makePathCommands(using rng: inout DesignSeededGenerator) -> [PathCommand] {
        var commands: [PathCommand] = []
        let count = 1 + Int(rng.next() % 3)
        for _ in 0..<count {
            switch rng.next() % 5 {
            case 0:
                let values = makeDoubles(using: &rng, count: 2)
                commands.append(.move(values))
            case 1:
                let values = makeDoubles(using: &rng, count: 2)
                commands.append(.line(values))
            case 2:
                let values = makeDoubles(using: &rng, count: 4)
                commands.append(.quad(values))
            case 3:
                let values = makeDoubles(using: &rng, count: 6)
                commands.append(.curve(values))
            default:
                commands.append(.close)
            }
        }
        return commands
    }

    private func makeChildren(using rng: inout DesignSeededGenerator, depth: Int) -> [Node] {
        var children: [Node] = []
        let count = Int(rng.next() % 3)
        for _ in 0..<count {
            children.append(makeNode(using: &rng, depth: depth - 1))
        }
        return children
    }

    private func makeNode(using rng: inout DesignSeededGenerator, depth: Int) -> Node {
        if depth <= 0 {
            let leaf = rng.next() % 5
            switch leaf {
            case 0:
                let minLength = makeDouble(using: &rng)
                let modifiers = makeModifiers(using: &rng)
                return .spacer(SpacerFields(minLength: minLength), modifiers)
            case 1:
                let color = makeString(using: &rng)
                let modifiers = makeModifiers(using: &rng)
                return .divider(DividerFields(color: color), modifiers)
            case 2:
                return makeTextNode(using: &rng)
            case 3:
                let name = makeString(using: &rng)
                let modifiers = makeModifiers(using: &rng)
                return .symbol(SymbolFields(name: name), modifiers)
            default:
                let shape = pick(ShapeKind.allCases, using: &rng)
                let fill = makeFill(using: &rng)
                let modifiers = makeModifiers(using: &rng)
                return .shape(ShapeFields(shape: shape, fill: fill), modifiers)
            }
        }

        let roll = rng.next() % 14
        switch roll {
        case 0:
            let spacing = makeDouble(using: &rng)
            let alignment = pick(HorizontalAlign.allCases, using: &rng)
            let children = makeChildren(using: &rng, depth: depth - 1)
            let modifiers = makeModifiers(using: &rng)
            return .vstack(
                VStackFields(spacing: spacing, alignment: alignment, children: children),
                modifiers
            )
        case 1:
            let spacing = makeDouble(using: &rng)
            let alignment = pick(VerticalAlign.allCases, using: &rng)
            let children = makeChildren(using: &rng, depth: depth - 1)
            let modifiers = makeModifiers(using: &rng)
            return .hstack(
                HStackFields(spacing: spacing, alignment: alignment, children: children),
                modifiers
            )
        case 2:
            let alignment = pick(WidgetAlignment.allCases, using: &rng)
            let children = makeChildren(using: &rng, depth: depth - 1)
            let modifiers = makeModifiers(using: &rng)
            return .zstack(
                ZStackFields(alignment: alignment, children: children),
                modifiers
            )
        case 3:
            let items = makeString(using: &rng)
            let child = makeNode(using: &rng, depth: depth - 1)
            let modifiers = makeModifiers(using: &rng)
            return .foreach(ForeachFields(items: items, child: child), modifiers)
        case 4:
            return makeTextNode(using: &rng)
        case 5:
            var asset: String? = nil
            var ref: String? = nil
            if rng.next() % 2 == 0 {
                asset = makeString(using: &rng)
            } else {
                ref = makeString(using: &rng)
            }
            let contentMode = pickOptional(ContentMode.allCases, using: &rng)
            let modifiers = makeModifiers(using: &rng)
            return .image(
                ImageFields(asset: asset, ref: ref, contentMode: contentMode),
                modifiers
            )
        case 6:
            let name = makeString(using: &rng)
            let fontSize = makeDouble(using: &rng)
            let modifiers = makeModifiers(using: &rng)
            return .symbol(
                SymbolFields(name: name, fontSize: fontSize),
                modifiers
            )
        case 7:
            let shape = pick(ShapeKind.allCases, using: &rng)
            let fill = makeFill(using: &rng)
            let stroke = makeFill(using: &rng)
            let strokeWidth = makeDouble(using: &rng)
            let modifiers = makeModifiers(using: &rng)
            return .shape(
                ShapeFields(
                    shape: shape, fill: fill, stroke: stroke, strokeWidth: strokeWidth
                ),
                modifiers
            )
        case 8:
            let commands = makePathCommands(using: &rng)
            let fill = makeFill(using: &rng)
            let stroke = makeFill(using: &rng)
            let strokeWidth = makeDouble(using: &rng)
            let modifiers = makeModifiers(using: &rng)
            return .path(
                PathFields(
                    commands: commands, fill: fill, stroke: stroke, strokeWidth: strokeWidth
                ),
                modifiers
            )
        case 9:
            let gradient = makeGradientFill(using: &rng)
            let modifiers = makeModifiers(using: &rng)
            return .gradient(GradientNodeFields(gradient: gradient), modifiers)
        case 10:
            let minLength = makeDouble(using: &rng)
            let modifiers = makeModifiers(using: &rng)
            return .spacer(SpacerFields(minLength: minLength), modifiers)
        case 11:
            let progress = makeString(using: &rng)
            let lineWidth = makeDouble(using: &rng)
            let color = makeString(using: &rng)
            let track = makeString(using: &rng)
            let modifiers = makeModifiers(using: &rng)
            return .ring(
                RingFields(
                    progress: progress, lineWidth: lineWidth, color: color, track: track
                ),
                modifiers
            )
        case 12:
            let values = makeString(using: &rng)
            let color = makeString(using: &rng)
            var highlightIndex: HighlightIndex? = nil
            if rng.next() % 2 == 0 {
                let number = makeDouble(using: &rng)
                highlightIndex = .number(number)
            } else {
                let expression = makeString(using: &rng)
                highlightIndex = .expression(expression)
            }
            let gap = makeDouble(using: &rng)
            let radius = makeDouble(using: &rng)
            let modifiers = makeModifiers(using: &rng)
            return .bars(
                BarsFields(
                    values: values, color: color, highlightIndex: highlightIndex,
                    gap: gap, radius: radius
                ),
                modifiers
            )
        default:
            let color = makeString(using: &rng)
            let modifiers = makeModifiers(using: &rng)
            return .divider(DividerFields(color: color), modifiers)
        }
    }

    private func makeDesign(using rng: inout DesignSeededGenerator) -> WidgetDesign {
        let name = makeString(using: &rng)
        // Top-level `data` must not be .null: WidgetDesign.data is optional and is
        // written with encodeIfPresent, so a stored .some(.null) is encoded as JSON
        // null, which decodeIfPresent then reads back as nil rather than
        // .some(.null). Such a value is invalid by construction and can never
        // round-trip. Nested nulls (allowNull: true below the top level) are fine.
        let data = makeJSONValue(using: &rng, depth: 2, allowNull: false)
        let layoutNode = makeNode(using: &rng, depth: 2)
        let layouts: [WidgetSize: Node] = [.small: layoutNode]
        return WidgetDesign(
            version: 1, name: name, data: data, bindings: nil,
            palette: nil, paletteDark: nil, layouts: layouts
        )
    }

    // MARK: - Fixture for unknown-key injection

    private func makeFixtureDesign() -> WidgetDesign {
        let textNode = Node.text(
            TextFields(
                value: "hi", font: FontValue(size: 12, weight: .bold), color: "red",
                tracking: 1, lineLimit: 2, align: .center, uppercase: true
            ),
            Modifiers(
                padding: .edges(PaddingEdges(top: 4, leading: 2)),
                frame: FrameValue(width: 100),
                offset: OffsetValue(x: 1, y: 2),
                opacity: 0.5
            )
        )
        let pathNode = Node.path(
            PathFields(
                commands: [
                    .move([0, 0]), .line([1, 1]), .quad([0, 0, 1, 1]),
                    .curve([0, 0, 1, 1, 2, 2]), .close,
                ],
                fill: .gradient(.linear(
                    stops: [
                        GradientStop(color: "red", at: 0),
                        GradientStop(color: "blue", at: 1),
                    ],
                    angle: 45
                )),
                stroke: .color("blue"), strokeWidth: 2
            ),
            Modifiers(background: .color("yellow"))
        )
        let shapeNode = Node.shape(
            ShapeFields(
                shape: .circle,
                fill: .gradient(.radial(
                    stops: [GradientStop(color: "red")],
                    center: UnitPoint(x: 0.5, y: 0.5),
                    radius: 0.5
                ))
            ),
            Modifiers()
        )
        let root = Node.vstack(
            VStackFields(spacing: 4, alignment: .center, children: [textNode, pathNode, shapeNode]),
            Modifiers(padding: .all(8))
        )
        return WidgetDesign(
            version: 1, name: "Fixture", data: nil,
            bindings: Bindings(countdown: CountdownBinding(target: "event")),
            palette: nil, paletteDark: nil, layouts: [.small: root]
        )
    }

    private func collectObjectPaths(
        in value: JSONValue, at path: [JSONPathStep] = [], into paths: inout [[JSONPathStep]]
    ) {
        switch value {
        case let .object(object):
            paths.append(path)
            for key in object.keys.sorted() {
                if let child = object[key] {
                    collectObjectPaths(in: child, at: path + [.key(key)], into: &paths)
                }
            }
        case let .array(array):
            for (index, element) in array.enumerated() {
                collectObjectPaths(in: element, at: path + [.index(index)], into: &paths)
            }
        default:
            break
        }
    }

    private func insertingUnknownKey(at path: [JSONPathStep], into value: JSONValue) -> JSONValue {
        guard let first = path.first else {
            guard case let .object(dict) = value else {
                return value
            }
            var object = dict
            object["__bogus__"] = .number(1)
            return .object(object)
        }
        let rest = Array(path.dropFirst())
        switch first {
        case let .key(key):
            guard case let .object(dict) = value, let child = dict[key] else {
                return value
            }
            var object = dict
            object[key] = insertingUnknownKey(at: rest, into: child)
            return .object(object)
        case let .index(index):
            guard case let .array(elements) = value, elements.indices.contains(index) else {
                return value
            }
            var array = elements
            array[index] = insertingUnknownKey(at: rest, into: array[index])
            return .array(array)
        }
    }

    // MARK: - Tests

    func testGeneratedDesignsRoundTrip() throws {
        for seed in 0..<150 {
            var rng = DesignSeededGenerator(seed: UInt64(seed))
            let design = makeDesign(using: &rng)
            let encoded = try JSONEncoder().encode(design)
            guard let decoded = decodeOrFail(
                WidgetDesign.self, from: encoded, "seed \(seed) failed to decode"
            ) else {
                continue
            }
            XCTAssertEqual(decoded, design, "seed \(seed)")
        }
    }

    func testUnknownKeyIsRejectedAtEveryObject() throws {
        let fixture = makeFixtureDesign()
        let encoded = try JSONEncoder().encode(fixture)
        guard let tree = decodeOrFail(
            JSONValue.self, from: encoded, "fixture failed to decode as JSON"
        ) else {
            return
        }
        var paths: [[JSONPathStep]] = []
        collectObjectPaths(in: tree, into: &paths)
        XCTAssertGreaterThan(paths.count, 10)
        for path in paths {
            let mutated = insertingUnknownKey(at: path, into: tree)
            let mutatedData = try JSONEncoder().encode(mutated)
            do {
                _ = try JSONDecoder().decode(WidgetDesign.self, from: mutatedData)
                XCTFail("unknown key at \(path) was accepted")
            } catch {
                // Expected: unknown keys are rejected at every level,
                // path command objects included.
            }
        }
    }

    func testRejectUnknownPathCommandKey() {
        let json = """
        {"version":1,"name":"X","layouts":{"small":{"type":"path","commands":[{"move":[0,0],"bogus":1},{"close":true,"bogus":2}]}}}
        """
        do {
            _ = try JSONDecoder().decode(WidgetDesign.self, from: Data(json.utf8))
            XCTFail("unknown path-command key was accepted")
        } catch {
            // Expected.
        }
    }
}
