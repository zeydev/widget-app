import XCTest
@testable import WidgetCore

/// Same cases as lang/chart.test.ts.
final class ChartMathTests: XCTestCase {
    func testDensityFollowsTheWidth() {
        XCTAssertEqual(ChartMath.slots(width: 138, line: false), 30)
        XCTAssertEqual(ChartMath.slots(width: 332, line: false), 54)
        XCTAssertEqual(ChartMath.slots(width: 138, line: true), 31)
        XCTAssertEqual(ChartMath.slots(width: 332, line: true), 55)
        XCTAssertEqual(ChartMath.slots(width: 3, line: false), 2)
        XCTAssertEqual([69, 76, 40, 10].map { ChartMath.ticks(radius: $0) }, [56, 56, 32, 24])
    }

    func testLineKeepsSpikesAndBarsKeepAverages() {
        let values: [Double?] = [1, 9, 1, 1, nil, nil, 2, 4]
        XCTAssertEqual(ChartMath.resample(values, slots: 4, line: true), [9, 1, nil, 4])
        XCTAssertEqual(ChartMath.resample(values, slots: 4, line: false), [5, 1, nil, 4])
        XCTAssertEqual(ChartMath.resample([1, 2], slots: 4, line: false), [1, 2])
        XCTAssertEqual([1, 7, 4].map { ChartMath.slot(of: $0, count: 8, slots: 4) }, [0, 3, 2])
        XCTAssertEqual(ChartMath.slot(of: 3, count: 5, slots: 9), 3)
    }

    func testMissingReadingBetweenCompressedPoints() {
        var history: [Double?] = (1...62).map { Double($0) }
        history[12] = nil
        XCTAssertEqual(ChartMath.breaks(history, slots: 31), [6])
        XCTAssertEqual(ChartMath.breaks([9, nil, 7, 6, nil, 4], slots: 3), [1, 2])
    }

    func testZeroAndSmallBarsHaveDifferentHeights() {
        XCTAssertEqual(ChartMath.barHeight(0, height: 48), 0)
        XCTAssertEqual(ChartMath.barHeight(0.001, height: 48), 1)
        XCTAssertEqual(ChartMath.barHeight(0.5, height: 48), 24)
    }

    func testExactMeterCountsAvoidFloatingPointSlivers() {
        for count in 1...120 {
            for n in 0...count {
                XCTAssertEqual(ChartMath.meterPosition(Double(n) / Double(count), count: count), Double(n))
            }
        }
        XCTAssertEqual(ChartMath.meterPosition(7.25 / 25, count: 25), 7.25, accuracy: 1e-12)
    }

    func testMetersFitAndRoundTrip() throws {
        XCTAssertEqual(ChartMath.meter(width: 138, height: 52, cells: 40).columns, 10)
        XCTAssertEqual(ChartMath.meter(width: 138, height: 52, cells: 41).columns, 11)
        XCTAssertEqual(ChartMath.meter(width: 138, height: 52, cells: nil).count, 21)
        for count in 1...120 {
            let plan = ChartMath.meter(width: 138, height: 52, cells: count)
            XCTAssertEqual(plan.count, count)
            XCTAssertEqual(plan.rows, (count + plan.columns - 1) / plan.columns)
            XCTAssertLessThan(plan.gap * Double(plan.rows), 52)
        }
        let json = #"{"type":"meter","progress":"data.have / 40","cells":40,"colors":["a","b"],"frame":{"height":50}}"#
        let node = try JSONDecoder().decode(Node.self, from: Data(json.utf8))
        XCTAssertEqual(try JSONDecoder().decode(Node.self, from: JSONEncoder().encode(node)), node)
        XCTAssertThrowsError(try JSONDecoder().decode(Node.self, from: Data(json.replacingOccurrences(of: ":40", with: ":121").utf8)))
    }

    func testRange() {
        func range(_ values: [Double?], _ scale: ChartScale, _ minSpan: Double = 0) -> [Double] {
            let range = ChartMath.range(values, scale: scale, minSpan: minSpan)
            return [range.low, range.high]
        }
        XCTAssertEqual(range([10, 40], .zero), [0, 40])
        XCTAssertEqual(range([10, 40], .zero, 100), [0, 100])
        XCTAssertEqual(range([10, 40], .fit), [0, 40])
        XCTAssertEqual(range([4, 7], .fit, 30), [-6, 34])
        XCTAssertEqual(range([0, 0], .zero), [0, 1])
        XCTAssertEqual(range([], .zero), [0, 1])
        XCTAssertLessThan(range([50, 50], .fit)[0], 50)
    }

    func testFineFieldsSurviveARoundTrip() throws {
        let json = """
        {"type":"zstack","children":[
        {"type":"ring","progress":"0.5","detail":"fine","colors":["a","b"]},
        {"type":"bars","values":"data.v","detail":"fine","colors":["a","b"],"scale":"fit","minSpan":4}]}
        """
        let node = try JSONDecoder().decode(Node.self, from: Data(json.utf8))
        XCTAssertEqual(try JSONDecoder().decode(Node.self, from: JSONEncoder().encode(node)), node)
        guard case let .zstack(fields, _) = node, case let .bars(bars, _) = fields.children[1] else {
            return XCTFail("expected bars")
        }
        XCTAssertEqual(bars.scale, .fit)
        XCTAssertEqual(bars.minSpan, 4)
    }
}
