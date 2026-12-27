import Foundation
import SharedStore
import SwiftUI
import UIKit
import XCTest
@testable import WidgetCore

final class LockScreenTests: XCTestCase {
    private func decode(_ json: String) throws -> WidgetDesign {
        try JSONDecoder().decode(WidgetDesign.self, from: Data(json.utf8))
    }

    private func weather() throws -> WidgetDesign {
        try decode("""
        {"version":1,"name":"Lisbon","data":{"note":"unchanged"},"layouts":{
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
        XCTAssertEqual(design.lockScreenContent(.circular, context: context), LockScreenContent(value: "Small"))
        var mediumOnly = design
        mediumOnly.layouts[.small] = nil
        XCTAssertEqual(mediumOnly.lockScreenContent(.circular, context: context), LockScreenContent(value: "-12°"))
        mediumOnly.lockScreen = ["circular": .gauge]
        XCTAssertFalse(mediumOnly.supports(.circular))
        XCTAssertTrue(mediumOnly.supports(.rectangular))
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
        expected.lockScreen = ["rectangular": .temperatureAndIcon, "circular": .temperatureAndIcon]
        let saved = try JSONEncoder().encode(XCTUnwrap(state.design))
        XCTAssertEqual(try JSONDecoder().decode(WidgetDesign.self, from: saved), expected)
        XCTAssertTrue(state.applyLockScreenEdit("On the circular Lock Screen just show temperature"))
        XCTAssertEqual(state.design?.lockScreen, ["rectangular": .temperatureAndIcon, "circular": .temperature])
        XCTAssertTrue(state.undo("undo"))
        XCTAssertEqual(state.design, expected)
        let turn = try XCTUnwrap(state.send("Rename it"))
        state.begin(turn)
        var renamed = original
        renamed.name = "New name"
        state.complete(turn.id, result: .init(design: renamed, reply: "Done"))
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
        design.lockScreen = ["circular": .temperatureAndIcon]
        let live = WidgetContext.make(design: design, now: .now, timeZone: .current,
            weather: WeatherData(place: "Lisbon", temp: 31, high: 32, low: 23,
                                 condition: "Clear", symbol: "sun.max", hourly: []))
        XCTAssertEqual(design.lockScreenContent(.circular, context: live),
                       LockScreenContent(value: "31°", symbol: "sun.max"))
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
        design.lockScreen = ["circular": .gauge]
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
