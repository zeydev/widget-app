import Foundation
import SharedStore
import SwiftUI
import UIKit
import XCTest
@testable import WidgetCore

final class LockScreenTests: XCTestCase {
    func testHomeScreenOnlyRequests() {
        for text in ["Lock-screen weather", "make a LOCKSCREEN", "circular widget", "a round version", "rectangular accessory"] {
            XCTAssertTrue(WidgetChatState.requestsLockScreen(text), text)
        }
        for text in ["a rectangular version", "a circular icon", "draw a circle", "a round Home Screen widget", "lock icon"] {
            XCTAssertFalse(WidgetChatState.requestsLockScreen(text), text)
        }
    }

    func testNewGenerationCannotSupplyAccessorySettings() throws {
        var state = WidgetChatState()
        let turn = try XCTUnwrap(state.send("Weather"))
        state.begin(turn)
        var generated = try weather()
        generated.lockScreen = [.circular: .icon]
        state.setPartialDesign(generated)
        XCTAssertNil(state.design?.lockScreen)
        XCTAssertTrue(state.complete(turn.id, result: .init(design: generated, reply: "Done")))
        generated.lockScreen = nil
        XCTAssertEqual(state.design, generated)
    }

    private func decode(_ json: String) throws -> WidgetDesign {
        try JSONDecoder().decode(WidgetDesign.self, from: Data(json.utf8))
    }

    private func weather() throws -> WidgetDesign {
        try decode("""
        {"version":1,"name":"Lisbon","data":{"note":"unchanged"},
         "bindings":{"weather":{"place":"Lisbon","latitude":38.7,"longitude":-9.1,"units":"metric"}},
         "layouts":{
          "medium":{"type":"vstack","children":[
            {"type":"text","font":{"size":12},"value":"Lisbon"},
            {"type":"text","font":{"size":45},"value":"{{ weather.temp }}°"},
            {"type":"symbol","name":"{{ weather.symbol }}","fontSize":24}]},
          "small":{"type":"text","font":{"size":20},"value":"Small"}
        }}
        """)
    }

    func testPublishedHomeLayoutsNeedNoMigration() throws {
        let design = try weather()
        XCTAssertNil(design.lockScreen)
        let context = WidgetContext.make(design: design, now: .now, timeZone: .current,
            weather: WeatherData(place: "Lisbon", temp: -12, high: 3, low: -15,
                                 condition: "Snow", symbol: "snowflake", hourly: []))
        XCTAssertEqual(design.lockScreenContent(.rectangular, context: context),
                       LockScreenContent(value: "-12°", detail: "Lisbon", symbol: "snowflake"))
        XCTAssertEqual(design.lockScreenContent(.circular, context: context),
                       LockScreenContent(value: "-12°", symbol: "snowflake"))
        var smallOnly = design
        smallOnly.layouts[.medium] = nil
        XCTAssertEqual(smallOnly.lockScreenContent(.circular, context: context), LockScreenContent(value: "Small"))
        var mediumOnly = design
        mediumOnly.layouts[.small] = nil
        XCTAssertEqual(mediumOnly.lockScreenContent(.circular, context: context), LockScreenContent(value: "-12°", symbol: "snowflake"))
        mediumOnly.lockScreen = [.circular: .gauge]
        XCTAssertFalse(mediumOnly.supports(.circular))
        XCTAssertTrue(mediumOnly.supports(.rectangular))
    }

    func testChosenTemperatureIsAWholeNumber() throws {
        var design = try weather()
        design.lockScreen = [.rectangular: .temperatureAndIcon, .circular: .temperature]
        let context = WidgetContext.make(design: design, now: .now, timeZone: .current,
            weather: WeatherData(place: "Makati", temp: 25.9, high: 32, low: 25,
                                 condition: "Clear", symbol: "moon.stars.fill", hourly: []))
        XCTAssertEqual(design.lockScreenContent(.rectangular, context: context)?.value, "26°")
        XCTAssertEqual(design.lockScreenContent(.circular, context: context)?.value, "26°")
    }

    func testPickerExcludesDecorationAndReflowsLongTextWithoutCuttingNumbers() throws {
        let art = try decode(#"{"version":1,"name":"Art","layouts":{"medium":{"type":"spacer"}}}"#)
        XCTAssertFalse(art.supports(.rectangular))
        XCTAssertFalse(art.supports(.circular))
        let design = try decode("""
        {"version":1,"name":"Count","layouts":{"large":{"type":"vstack","children":[
          {"type":"text","font":{"size":54},"value":"This heading would overflow both surfaces"},
          {"type":"text","font":{"size":27},"value":"123456789"}
        ]}}}
        """)
        for family in LockScreenFamily.allCases {
            XCTAssertEqual(design.lockScreenContent(family, context: nil)?.value, "123456789")
        }
        XCTAssertLessThan(try XCTUnwrap(LockScreenContent.compact("123456789")).count, 9)
        XCTAssertNil(LockScreenContent.compact("10:30"))
        XCTAssertNil(LockScreenContent.compact("2345 km"))
    }

    func testScopedChatRoundTripUndoAndSubsequentHomeEdit() throws {
        let original = try weather()
        var state = WidgetChatState(original: original)
        XCTAssertFalse(state.applyLockScreenEdit("Make the Home Screen blue"))
        XCTAssertTrue(state.applyLockScreenEdit("For the Lock Screen version, just show the temperature and weather icon"))
        XCTAssertTrue(state.canSave)
        var expected = original
        expected.lockScreen = [.rectangular: .temperatureAndIcon, .circular: .temperatureAndIcon]
        let saved = try JSONEncoder().encode(XCTUnwrap(state.design))
        XCTAssertEqual(try JSONDecoder().decode(WidgetDesign.self, from: saved), expected)
        XCTAssertTrue(state.applyLockScreenEdit("On the circular Lock Screen just show temperature"))
        XCTAssertEqual(state.design?.lockScreen, [.rectangular: .temperatureAndIcon, .circular: .temperature])
        XCTAssertTrue(state.undo("undo"))
        XCTAssertEqual(state.design, expected)
        let turn = try XCTUnwrap(state.send("Rename it"))
        state.begin(turn)
        var renamed = original
        renamed.name = "New name"
        XCTAssertTrue(state.complete(turn.id, result: .init(design: renamed, reply: "Done")))
        XCTAssertEqual(state.design?.name, "New name")
        XCTAssertEqual(state.design?.lockScreen, expected.lockScreen)
        XCTAssertTrue(state.applyLockScreenEdit("Reset Lock Screen to automatic"))
        XCTAssertNil(state.design?.lockScreen)
    }

    func testRingFallbackAndUnavailableRequests() throws {
        let ring = try decode(#"{"version":1,"name":"Goal","layouts":{"small":{"type":"ring","progress":"1.5"}}}"#)
        let context = WidgetContext.make(design: ring, now: .now, timeZone: .current)
        XCTAssertEqual(ring.lockScreenContent(.circular, context: context)?.progress, 1)
        var state = WidgetChatState(original: ring)
        XCTAssertTrue(state.applyLockScreenEdit("Lock Screen: just temperature"))
        XCTAssertEqual(state.design, ring)
        XCTAssertFalse(state.canUndo)
        XCTAssertFalse(state.canSave)
    }

    func testOverrideUsesLiveWeatherAndNeverInventsReadings() throws {
        var design = try weather()
        design.lockScreen = [.circular: .temperatureAndIcon]
        let live = WidgetContext.make(design: design, now: .now, timeZone: .current,
            weather: WeatherData(place: "Lisbon", temp: 31, high: 32, low: 23,
                                 condition: "Clear", symbol: "sun.max", hourly: []))
        XCTAssertEqual(design.lockScreenContent(.circular, context: live),
                       LockScreenContent(value: "31°", symbol: "sun.max", pairsIconWithValue: true))
        let empty = WidgetContext.make(design: design, now: .now, timeZone: .current, weather: .missing)
        XCTAssertNil(design.lockScreenContent(.circular, context: empty))
    }

    func testPickerReadsLegacyIndexAndSkipsMissingCorruptAndIncompatibleFiles() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = DesignStore(directory: directory)
        XCTAssertTrue(LockScreenFamily.circular.suggestions(in: store).isEmpty)
        let rows = ["missing", "broken", "one", "two"].map {
            PublishedDesignSummary(id: $0, name: $0, sizes: ["small", "medium"], updatedAt: .now)
        }
        try store.writeIndex(PublishedDesignIndex(designs: rows))
        try store.writeDesign(id: "broken", json: Data("bad".utf8))
        var design = try weather()
        try store.writeDesign(id: "two", json: JSONEncoder().encode(design))
        design.lockScreen = [.circular: .gauge]
        try store.writeDesign(id: "one", json: JSONEncoder().encode(design))
        XCTAssertEqual(LockScreenFamily.rectangular.suggestions(in: store).map(\.id), ["one", "two"])
        XCTAssertEqual(LockScreenFamily.circular.suggestions(in: store).map(\.id), ["two"])
    }

    @MainActor
    func testLastHeroDigitRemainsVisibleInBothAppearances() throws {
        for scheme in [ColorScheme.light, .dark] {
            for family in LockScreenFamily.allCases {
                @MainActor func pixels(_ number: String) throws -> Data {
                    let design = try decode("""
                    {"version":1,"name":"Count","layouts":{"medium":{
                      "type":"text","font":{"size":60},"value":"\(number)"
                    }}}
                    """)
                    let view = WidgetView(design: design, size: .medium, now: .now,
                                          timeZone: .current, colorScheme: scheme)
                        .lockScreen(family)
                        .frame(width: family == .circular ? 58 : 150, height: 58)
                        .environment(\.colorScheme, scheme)
                    return try XCTUnwrap(ImageRenderer(content: view).uiImage?.pngData())
                }
                // Identical suffix clipping, an ellipsis or a placeholder would give equal images.
                XCTAssertNotEqual(try pixels("123451"), try pixels("123458"))
            }
        }
    }

    func testOnlyExplicitRequestsChangeAnExistingDesign() throws {
        let original = try weather()
        var state = WidgetChatState(original: original)
        XCTAssertFalse(state.applyLockScreenEdit("Show the temperature of my HomeKit accessory"))
        XCTAssertFalse(state.applyLockScreenEdit("Draw a lock icon on the Home Screen"))
        XCTAssertFalse(state.applyLockScreenEdit("Make the icon in this layout a circle"))
        XCTAssertFalse(state.applyLockScreenEdit("Make the Home Screen layout rectangular"))
        XCTAssertFalse(state.applyLockScreenEdit("Change the rectangular layout on the Home Screen"))
        XCTAssertFalse(state.applyLockScreenEdit("Use a circular icon in the medium version"))
        XCTAssertFalse(state.applyLockScreenEdit("Draw a circle behind the value on the large layout"))
        XCTAssertTrue(state.turns.isEmpty)
        XCTAssertTrue(state.applyLockScreenEdit("On the Lock Screen only show the icon, not temperature"))
        XCTAssertEqual(state.design?.lockScreen?[.rectangular], .icon)
        XCTAssertTrue(state.applyLockScreenEdit("Lock Screen: remove the icon"))
        XCTAssertEqual(state.design?.lockScreen?[.circular], .value)
        XCTAssertTrue(state.applyLockScreenEdit("Round the temperature on the Lock Screen"))
        XCTAssertEqual(state.design?.lockScreen?[.circular], state.design?.lockScreen?[.rectangular])
        XCTAssertTrue(state.applyLockScreenEdit("For the circular version just show the temperature"))
        XCTAssertEqual(state.design?.lockScreen?[.circular], .temperature)
        let previous = state.design
        XCTAssertTrue(state.applyLockScreenEdit("Show a Lock Screen gauge and make the Home Screen green"))
        XCTAssertEqual(state.design, previous)
        let turns = try JSONDecoder().decode([WidgetChatTurn].self, from: JSONEncoder().encode(state.completedTurns))
        state = WidgetChatState(original: previous, turns: turns)
        let next = try XCTUnwrap(state.send("Make it green"))
        state.begin(next)
        XCTAssertEqual(state.lastRequest?.earlier, [])
    }

    func testHomeSizeRequestsReachTheGeneratorAndKeepLockScreenChoices() throws {
        var original = try weather()
        original.layouts = [.small: try XCTUnwrap(original.layouts.values.first)]
        var state = WidgetChatState(original: original)
        for prompt in ["Generate a rectangular version", "add a rectangle layout", "make the rectangular version warmer",
                       "can you generate another one that's rectangle", "add all sizes"] {
            XCTAssertFalse(state.applyLockScreenEdit(prompt), prompt)
        }
        XCTAssertTrue(state.applyLockScreenEdit("For the rectangular accessory just show the temperature"))
        XCTAssertEqual(state.design?.lockScreen, [.rectangular: .temperature])

        let turn = try XCTUnwrap(state.send("Generate a rectangular version"))
        state.begin(turn)
        var expanded = original
        expanded.layouts[.medium] = original.layouts[.small]
        XCTAssertTrue(state.complete(turn.id, result: .init(design: expanded, reply: "Added")))
        XCTAssertEqual(state.previewSize(initial: .small), .medium)
        XCTAssertEqual(state.design?.lockScreen, [.rectangular: .temperature])
        XCTAssertTrue(state.applyLockScreenEdit("On the circular Lock Screen just show temperature"))
        XCTAssertEqual(state.settledSizes, [.small, .medium])
        XCTAssertTrue(state.undo("undo"))
        XCTAssertEqual(state.previewSize(initial: .small), .medium)
        XCTAssertTrue(state.undo("undo"))
        XCTAssertEqual(state.settledSizes, [.small])
        XCTAssertEqual(state.design?.lockScreen, [.rectangular: .temperature])
    }

    func testExistingSizeReplyIgnoresLockScreenChoicesKeptOnThePhone() throws {
        var returned = try weather()
        returned.layouts = [.medium: try XCTUnwrap(returned.layouts.values.first)]
        var existing = returned
        existing.lockScreen = [.circular: .temperature]
        func reply(_ design: WidgetDesign, _ prompt: String) -> String? {
            LocalBridgeGenerationService.sizeReply(existing: existing, design: design, prompt: prompt)
        }
        XCTAssertEqual(reply(returned, "Make a rectangular version of this"), "Those sizes are already in the preview.")
        XCTAssertNil(reply(returned, "make it warmer"))
        var renamed = returned
        renamed.name = "Something else"
        XCTAssertNil(reply(renamed, "Make a rectangular version of this"))
        var expanded = returned
        expanded.layouts[.large] = returned.layouts[.medium]
        XCTAssertEqual(reply(expanded, "add a large version"), "I added Large. Open the preview to switch sizes.")
        let unavailable = LocalBridgeGenerationService.extraLargeUnavailable
        if WidgetSize.extraLarge.isAvailable {
            XCTAssertNil(reply(returned, "add extra large"))
        } else {
            XCTAssertEqual(reply(returned, "add extra large"), unavailable)
            XCTAssertEqual(reply(expanded, "add large and extra large"), "I added Large. Open the preview to switch sizes. " + unavailable)
        }
    }

    func testMissingWeatherDoesNotProduceFakeReadingsOrAnUnusableOverride() throws {
        var design = try weather()
        design.bindings = nil
        var state = WidgetChatState(original: design)
        XCTAssertTrue(state.applyLockScreenEdit("Lock Screen temperature and weather icon"))
        XCTAssertEqual(state.design, design)
        XCTAssertFalse(state.canSave)
        let unavailable = try decode("""
        {"version":1,"name":"High and low","layouts":{"small":{
          "type":"text","font":{"size":24},"value":"H {{ weather.high }}° L {{ weather.low }}°"
        }}}
        """)
        let context = WidgetContext.make(design: unavailable, now: .now, timeZone: .current, weather: .missing)
        XCTAssertNil(unavailable.lockScreenContent(.rectangular, context: context))
        XCTAssertFalse(unavailable.supports(.rectangular))
    }

    func testUnchangedGenerationKeepsOverrideAndDoesNotAddUndoOrChange() throws {
        let original = try weather()
        var previous = original
        previous.lockScreen = [.rectangular: .temperatureAndIcon]
        var state = WidgetChatState(original: previous)
        let turn = try XCTUnwrap(state.send("Leave it as is"))
        state.begin(turn)
        state.setPartialDesign(original)
        XCTAssertFalse(state.complete(turn.id, result: .init(design: original, reply: "Kept")))
        XCTAssertEqual(state.design, previous)
        XCTAssertEqual(state.changes, 0)
        XCTAssertFalse(state.canUndo)
        XCTAssertFalse(state.canSave)
    }

    func testCircularKeepsAnIconWhenTheHeadingIsTooWide() throws {
        let design = try decode("""
        {"version":1,"name":"Wide","layouts":{"small":{"type":"vstack","children":[
          {"type":"text","font":{"size":24},"value":"WWWWWWWW"},
          {"type":"symbol","name":"star"}
        ]}}}
        """)
        let context = WidgetContext.make(design: design, now: .now, timeZone: .current)
        XCTAssertEqual(design.lockScreenContent(.circular, context: context)?.symbol, "star")
    }

    func testBundledKeyValuesStayConsistentAcrossFamilies() throws {
        let root = try XCTUnwrap(Bundle.module.resourceURL).appendingPathComponent("Fixtures/examples")
        let time = Date(timeIntervalSince1970: 1_796_895_000)
        for name in ["countdown", "habits"] {
            let design = try JSONDecoder().decode(WidgetDesign.self, from: Data(contentsOf: root.appendingPathComponent("\(name).json")))
            let context = WidgetContext.make(design: design, now: time, timeZone: TimeZone(secondsFromGMT: 0)!)
            let rectangle = try XCTUnwrap(design.lockScreenContent(.rectangular, context: context)?.value)
            XCTAssertTrue(rectangle.first?.isNumber == true)
            XCTAssertEqual(design.lockScreenContent(.circular, context: context)?.value, rectangle, name)
        }
    }

    func testCircularUsesTheShorterReadingFromAnotherSizeBeforeAHeading() throws {
        let root = try XCTUnwrap(Bundle.module.resourceURL).appendingPathComponent("Fixtures/examples")
        for (file, expected) in [("water-tracker", "5 of 8"), ("button-tracker", "0 of 8")] {
            let data = try Data(contentsOf: root.appendingPathComponent("\(file).json"))
            let design = try JSONDecoder().decode(WidgetDesign.self, from: data)
            let context = WidgetContext.make(design: design, now: .now, timeZone: .current)
            XCTAssertEqual(design.lockScreenContent(.circular, context: context)?.value, expected)
        }
    }

    func testWeatherDependencyDoesNotSuppressAnIndependentReading() throws {
        let design = try decode("""
        {"version":1,"name":"Stats","layouts":{"small":{"type":"vstack","children":[
          {"type":"text","font":{"size":30},"value":"42"},
          {"type":"text","font":{"size":12},"value":"{{ weather.temp }}°"}
        ]}}}
        """)
        let context = WidgetContext.make(design: design, now: .now, timeZone: .current, weather: .missing)
        XCTAssertTrue(design.supports(.rectangular))
        XCTAssertEqual(design.lockScreenContent(.rectangular, context: context)?.value, "42")
    }

    func testUnclearOrMixedShapesNeverRewriteBoth() throws {
        let design = try weather()
        for prompt in ["On the Lock Screen, temperature in the circle, icon in the rectangle",
                       "Keep the circular Lock Screen unchanged and add an icon to the rectangular one",
                       "On the Lock Screen show temperature but not on the circle"] {
            var state = WidgetChatState(original: design)
            XCTAssertTrue(state.applyLockScreenEdit(prompt))
            XCTAssertEqual(state.design, design, prompt)
        }
    }

    func testCheckerParity() throws {
        func withChoice(_ json: String) throws -> WidgetDesign {
            try decode("""
            {"version":1,"name":"Test","layouts":{"small":{"type":"spacer"}},"lockScreen":\(json)}
            """)
        }
        for bad in ["null", "[]", "{}", #""temperature""#, #"{"inline":"value"}"#,
                    #"{"circular":null}"#, #"{"rectangular":"full"}"#, #"{"circular":{"type":"text"}}"#] {
            XCTAssertThrowsError(try withChoice(bad))
        }
        for focus in ["value", "icon", "valueAndIcon", "gauge", "temperature", "temperatureAndIcon", "weatherIcon"] {
            XCTAssertNoThrow(try withChoice(#"{"rectangular":"\#(focus)","circular":"\#(focus)"}"#))
        }
    }
}
