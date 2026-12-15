import Foundation
import XCTest
@testable import WidgetCore

final class SampleWidgetGenerationTests: XCTestCase {
    func testSingleSizeAndAllSizesUseTheSameSeed() throws {
        let sample = try fixture("note")
        let prompt = "Some things to remember"
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let calendar = Calendar(identifier: .gregorian)
        let single = try XCTUnwrap(SampleWidgetGeneration.build(
            prompt: prompt, sample: sample, sizes: [.large], now: now, calendar: calendar
        ))
        let all = try XCTUnwrap(SampleWidgetGeneration.build(
            prompt: prompt, sample: sample, sizes: WidgetSize.allCases, now: now, calendar: calendar
        ))
        XCTAssertEqual(Set(single.design.layouts.keys), [.large])
        XCTAssertEqual(Set(all.design.layouts.keys), Set(WidgetSize.allCases))
        XCTAssertEqual(single.design.layout(for: .large), all.design.layout(for: .large))
        XCTAssertEqual(single.design, try JSONDecoder().decode(
            WidgetDesign.self, from: JSONEncoder().encode(single.design)
        ))
    }

    func testCountdownBindsToNextWeekendAndKeepsLayoutData() throws {
        let seed = try fixture("countdown")
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let design = try XCTUnwrap(SampleWidgetGeneration.build(
            prompt: "a countdown to the weekend", sample: seed,
            sizes: [.large], now: now, calendar: calendar
        )?.design)
        let timestamp = try XCTUnwrap(design.bindings?.countdown?.target)
        XCTAssertEqual(ISO8601DateFormatter().date(from: timestamp), calendar.nextWeekend(startingAfter: now)?.start)
        guard case let .object(data) = design.data else { return XCTFail("Expected layout bindings") }
        XCTAssertNotNil(data["habits"])
    }

    func testCountdownBuildKeepsExistingWeatherBinding() throws {
        var seed = try fixture("countdown")
        seed.bindings = Bindings(weather: WeatherBinding(
            place: "Paris", latitude: 48.85, longitude: 2.35, units: .metric
        ))
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let calendar = Calendar(identifier: .gregorian)
        let design = try XCTUnwrap(SampleWidgetGeneration.build(
            prompt: "a countdown to the weekend", sample: seed,
            sizes: [.large], now: now, calendar: calendar
        )?.design)
        XCTAssertNotNil(design.bindings?.countdown)
        XCTAssertEqual(design.bindings?.weather, seed.bindings?.weather)
    }

    func testCountdownBuildKeepsExistingHealthBinding() throws {
        var seed = try fixture("countdown")
        seed.bindings = Bindings(health: HealthBinding(metrics: [.steps, .sleep]))
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let calendar = Calendar(identifier: .gregorian)
        let design = try XCTUnwrap(SampleWidgetGeneration.build(
            prompt: "a countdown to the weekend", sample: seed,
            sizes: [.large], now: now, calendar: calendar
        )?.design)
        XCTAssertNotNil(design.bindings?.countdown)
        XCTAssertEqual(design.bindings?.health, seed.bindings?.health)
    }

    func testRefinementKeepsLayoutAndCanRenameOrChangePalette() throws {
        let sample = try fixture("note")
        let dark = SampleWidgetGeneration.refine(sample, prompt: "make it darker").design
        XCTAssertNotEqual(dark.palette, sample.palette)
        XCTAssertEqual(dark.layouts, sample.layouts)
        XCTAssertEqual(SampleWidgetGeneration.refine(dark, prompt: "Call it Weekend plans.").design.name, "Weekend plans")
        XCTAssertEqual(SampleWidgetGeneration.refine(dark, prompt: "Something unsupported").design, dark)
    }

    private func fixture(_ name: String) throws -> WidgetDesign {
        let url = try XCTUnwrap(Bundle.module.url(
            forResource: name, withExtension: "json", subdirectory: "Fixtures/examples"
        ))
        return try JSONDecoder().decode(WidgetDesign.self, from: Data(contentsOf: url))
    }
}
