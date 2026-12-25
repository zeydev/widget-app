import XCTest
@testable import WidgetCore

final class ArtSceneTests: XCTestCase {
    private func scene(_ inner: String) -> ArtScene? {
        ArtScene(svg: "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 170 170\">\(inner)</svg>")
    }

    private func path(_ d: String) -> [ArtSegment]? {
        guard case let .shape(shape)? = scene("<path d=\"\(d)\"/>")?.items.first else { return nil }
        return shape.segments
    }

    func testEveryExampleDrawingIsRead() throws {
        let folder = try XCTUnwrap(Bundle.module.url(forResource: "Fixtures/art", withExtension: nil))
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        XCTAssertGreaterThanOrEqual(files.count, 7)
        for file in files {
            let art = try XCTUnwrap(ArtScene(svg: String(contentsOf: file, encoding: .utf8)), file.lastPathComponent)
            XCTAssertEqual(art.width, file.lastPathComponent.contains("small") ? 170 : 364)
            XCTAssertGreaterThan(art.items.count, 5)
        }
    }

    func testAnythingOutsideTheSubsetIsRefused() {
        XCTAssertNotNil(scene("<rect width=\"10\" height=\"10\"/>"))
        for bad in [
            "<script>x</script>", "<image href=\"https://a.com/x.png\"/>", "<rect fill=\"red\"/>", "<rect fill=\"url(#gone)\"/>",
            "<g>", "</g>", "<text>hi</text>", "<!-- x -->", "<path d=\"L1 1\"/>", "<path d=\"M1\"/>", "<path d=\"M1 1X2\"/>",
            "<rect width=\"1e9\"/>", "<rect width=\"nan\"/>", "<g transform=\"spin(3)\"/>", "<circle r='3'/>",
            String(repeating: "<rect/>", count: 141),
            String(repeating: "<g>", count: 13) + String(repeating: "</g>", count: 13),
        ] { XCTAssertNil(scene(bad), bad) }
        XCTAssertNil(ArtScene(svg: ""))
        XCTAssertNil(ArtScene(svg: "<svg viewBox=\"0 0 170 170\">"))
    }

    func testGroundIsTheFirstShapesColour() {
        XCTAssertEqual(scene("<g><rect width=\"170\" height=\"170\" fill=\"#FF0000\"/></g><circle r=\"3\" fill=\"#00FF00\"/>")?.ground, RGBA(red: 1, green: 0, blue: 0))
        let wash = "<defs><linearGradient id=\"a\"><stop offset=\"0\" stop-color=\"#FF0000\"/><stop offset=\"1\" stop-color=\"#0000FF\"/></linearGradient></defs>"
        XCTAssertEqual(scene(wash + "<rect width=\"170\" height=\"170\" fill=\"url(#a)\"/>")?.ground, RGBA(red: 0.5, green: 0, blue: 0.5))
        XCTAssertNil(scene("")?.ground)
    }

    func testPathCommands() {
        XCTAssertEqual(path("M10 10h5v5l-5-5z"), [.move(10, 10), .line(15, 10), .line(15, 15), .line(10, 10), .close])
        // Pairs after a move are lines, and numbers may touch.
        XCTAssertEqual(path("m1 1 2 2.5.5"), nil)
        XCTAssertEqual(path("m1 1 2 2-.5.5"), [.move(1, 1), .line(3, 3), .line(2.5, 3.5)])
        // A short curve mirrors the last control point.
        XCTAssertEqual(path("M0 0C0 1 2 3 4 4S6 7 8 8"), [.move(0, 0), .cubic(0, 1, 2, 3, 4, 4), .cubic(6, 5, 6, 7, 8, 8)])
        // After a close, a relative move starts from the start of the last part.
        XCTAssertEqual(path("M5 5L9 5zm1 1l1 0"), [.move(5, 5), .line(9, 5), .close, .move(6, 6), .line(7, 6)])
    }

    func testArcEndsWhereItSaysAndStaysOnItsCircle() throws {
        let arc = try XCTUnwrap(path("M10 0A10 10 0 0 1 0 10"))
        XCTAssertEqual(arc.count, 2)
        guard case let .cubic(x1, y1, x2, y2, x, y) = arc[1] else { return XCTFail("not a curve") }
        XCTAssertEqual(x, 0); XCTAssertEqual(y, 10)
        let midX = (10 + 3 * x1 + 3 * x2 + x) / 8, midY = (0 + 3 * y1 + 3 * y2 + y) / 8
        XCTAssertEqual((midX * midX + midY * midY).squareRoot(), 10, accuracy: 0.01)
        // The long way round takes three quarters of the circle.
        XCTAssertEqual(path("M10 0A10 10 0 1 0 0 10")?.count, 4)
    }

    func testTransformsRunLastWrittenFirst() throws {
        guard case let .group(group)? = scene("<g transform=\"translate(10 0) scale(2)\"/>")?.items.first else { return XCTFail("no group") }
        XCTAssertEqual(group.transform, ArtMatrix(a: 2, d: 2, tx: 10))
        guard case let .group(turned)? = scene("<g transform=\"rotate(90 5 5)\"/>")?.items.first else { return XCTFail("no group") }
        // (5, 0) goes to (10, 5).
        XCTAssertEqual(5 * turned.transform.a + turned.transform.tx, 10, accuracy: 1e-9)
        XCTAssertEqual(5 * turned.transform.b + turned.transform.ty, 5, accuracy: 1e-9)
    }

    func testStylePassesDownAndGradientsAreRead() throws {
        let art = try XCTUnwrap(scene("""
        <defs><radialGradient id="a" cx="25%" gradientUnits="userSpaceOnUse"><stop offset="50%" stop-color="#FF0000" stop-opacity="0.5"/><stop offset="0.2" stop-color="#00FF00"/></radialGradient>
        <clipPath id="c"><circle cx="5" cy="5" r="5"/></clipPath></defs>
        <g fill="none" stroke="url(#a)" stroke-width="2" clip-path="url(#c)" opacity="0.4"><path d="M0 0L1 1"/><path d="M0 0L1 1" fill="#0000FF"/></g>
        """))
        XCTAssertEqual(art.gradients["a"]?.stops.map(\.offset), [0.5, 0.5])
        XCTAssertEqual(art.gradients["a"]?.cx, 0.25)
        XCTAssertEqual(art.clips["c"]?.count, 1)
        guard case let .group(group)? = art.items.first, case let .shape(one) = group.items[0], case let .shape(two) = group.items[1] else { return XCTFail("shape of the tree") }
        XCTAssertEqual(group.opacity, 0.4); XCTAssertEqual(group.clip, "c")
        XCTAssertEqual(one.style.fill, ArtPaint.none); XCTAssertEqual(one.style.stroke, .gradient("a"))
        XCTAssertEqual(two.style.fill, .color(0x0000FF)); XCTAssertEqual(two.style.strokeWidth, 2)
    }
}
