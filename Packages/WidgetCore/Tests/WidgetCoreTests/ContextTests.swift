import Foundation
import SharedStore
import XCTest
@testable import WidgetCore

final class ContextTests: XCTestCase {
    let now = ISO8601DateFormatter().date(from: "2026-12-10T09:30:00Z")!
    let utc = TimeZone(secondsFromGMT: 0)!

    func sampleDesign() throws -> WidgetDesign {
        let json = """
        {
          "version": 1,
          "name": "Test",
          "data": { "trip": "Kyoto", "habits": [{ "name": "Read", "done": true }] },
          "bindings": { "countdown": { "target": "2026-12-12T11:30:00Z" } },
          "layouts": { "small": { "type": "spacer" } }
        }
        """
        return try JSONDecoder().decode(WidgetDesign.self, from: Data(json.utf8))
    }

    func objectField(_ value: EvalValue, _ key: String) -> EvalValue? {
        guard case let .object(fields) = value else { return nil }
        return fields[key]
    }

    func testDateFields() throws {
        let context = WidgetContext.make(design: try sampleDesign(), now: now, timeZone: utc)
        let date = try XCTUnwrap(context.values["date"])
        XCTAssertEqual(objectField(date, "year"), .number(2026))
        XCTAssertEqual(objectField(date, "month"), .number(12))
        XCTAssertEqual(objectField(date, "day"), .number(10))
        XCTAssertEqual(objectField(date, "weekday"), .number(5))
        XCTAssertEqual(objectField(date, "hour"), .number(9))
        XCTAssertEqual(objectField(date, "minute"), .number(30))
        XCTAssertEqual(objectField(date, "monthName"), .string("December"))
        XCTAssertEqual(objectField(date, "weekdayName"), .string("Thursday"))
        XCTAssertEqual(objectField(date, "dayOfYear"), .number(344))
        XCTAssertEqual(objectField(date, "isWeekend"), .bool(false))
        XCTAssertEqual(objectField(date, "now"), .date(now))
    }

    func testCountdownFields() throws {
        let context = WidgetContext.make(design: try sampleDesign(), now: now, timeZone: utc)
        let countdown = try XCTUnwrap(context.values["countdown"])
        XCTAssertEqual(objectField(countdown, "days"), .number(2))
        XCTAssertEqual(objectField(countdown, "hours"), .number(2))
        XCTAssertEqual(objectField(countdown, "minutes"), .number(0))
        XCTAssertEqual(objectField(countdown, "totalHours"), .number(50))
        XCTAssertEqual(objectField(countdown, "isPast"), .bool(false))
        XCTAssertEqual(objectField(countdown, "targetLabel"), .string("Dec 12, 2026"))
    }

    func testCountdownOmittedWithoutBinding() throws {
        var design = try sampleDesign()
        design.bindings = nil
        let context = WidgetContext.make(design: design, now: now, timeZone: utc)
        XCTAssertNil(context.values["countdown"])
        let engine = ExpressionEngine()
        XCTAssertEqual(engine.evaluate("countdown.days", context: context), .null)
    }

    func testWeatherSample() throws {
        let context = WidgetContext.make(design: try sampleDesign(), now: now, timeZone: utc)
        let weather = try XCTUnwrap(context.values["weather"])
        XCTAssertEqual(objectField(weather, "place"), .string("Lisbon"))
        XCTAssertEqual(objectField(weather, "temp"), .number(21))
        XCTAssertEqual(objectField(weather, "high"), .number(24))
        XCTAssertEqual(objectField(weather, "low"), .number(15))
        XCTAssertEqual(objectField(weather, "condition"), .string("Clear"))
        XCTAssertEqual(objectField(weather, "symbol"), .string("sun.max.fill"))
        guard case let .array(hourly)? = objectField(weather, "hourly") else {
            XCTFail("hourly missing")
            return
        }
        XCTAssertEqual(hourly.count, 6)
        XCTAssertEqual(objectField(hourly[0], "temp"), .number(21))
        XCTAssertEqual(objectField(hourly[0], "hour"), .string("10:00"))
        XCTAssertEqual(objectField(hourly[5], "temp"), .number(18))
        XCTAssertEqual(objectField(hourly[5], "hour"), .string("15:00"))
    }

    func testWeatherOverrideReplacesSample() throws {
        let injected = WeatherData(
            place: "Kyoto",
            temp: 9,
            high: 12,
            low: 4,
            condition: "Rain",
            symbol: "cloud.rain.fill",
            hourly: [HourlyWeather(hour: "13:00", temp: 10, symbol: "cloud.rain.fill")]
        )
        let context = WidgetContext.make(
            design: try sampleDesign(), now: now, timeZone: utc, weather: injected
        )
        let weather = try XCTUnwrap(context.values["weather"])
        XCTAssertEqual(objectField(weather, "place"), .string("Kyoto"))
        XCTAssertEqual(objectField(weather, "temp"), .number(9))
        XCTAssertEqual(objectField(weather, "high"), .number(12))
        XCTAssertEqual(objectField(weather, "low"), .number(4))
        XCTAssertEqual(objectField(weather, "condition"), .string("Rain"))
        XCTAssertEqual(objectField(weather, "symbol"), .string("cloud.rain.fill"))
        guard case let .array(hourly)? = objectField(weather, "hourly") else {
            XCTFail("hourly missing")
            return
        }
        XCTAssertEqual(hourly.count, 1)
        XCTAssertEqual(objectField(hourly[0], "temp"), .number(10))
        XCTAssertEqual(objectField(hourly[0], "hour"), .string("13:00"))
        XCTAssertEqual(objectField(hourly[0], "symbol"), .string("cloud.rain.fill"))
    }

    func testDataFields() throws {
        let context = WidgetContext.make(design: try sampleDesign(), now: now, timeZone: utc)
        XCTAssertEqual(objectField(try XCTUnwrap(context.values["data"]), "trip"), .string("Kyoto"))
    }

    // SharedStore is an explicit dependency of the WidgetCoreTests target
    // in Package.swift, so WidgetInteractionState is available here.

    func testStateFieldsFromStoredValues() throws {
        let changed = now.addingTimeInterval(-3600)
        let state = WidgetInteractionState(
            values: [
                "glasses": .number(2),
                "goalMet": .bool(true),
                "note": .string("hi"),
            ],
            changedAt: ["glasses": changed]
        )
        let context = WidgetContext.make(
            design: try sampleDesign(), now: now, timeZone: utc, state: state
        )
        let engine = ExpressionEngine()
        XCTAssertEqual(engine.evaluate("state.glasses", context: context), .number(2))
        XCTAssertEqual(
            engine.evaluate("state.glassesChangedAt", context: context), .date(changed)
        )
        XCTAssertEqual(engine.evaluate("state.goalMet", context: context), .bool(true))
        XCTAssertEqual(engine.evaluate("state.note", context: context), .string("hi"))
        XCTAssertEqual(engine.evaluate("state.missing", context: context), .null)
        XCTAssertEqual(engine.evaluate("state.missing == null", context: context), .bool(true))
    }

    func testStateChangedAtWinsOnCollision() throws {
        let changed = now.addingTimeInterval(-60)
        let state = WidgetInteractionState(
            values: ["glassesChangedAt": .string("stored")],
            changedAt: ["glasses": changed]
        )
        let context = WidgetContext.make(
            design: try sampleDesign(), now: now, timeZone: utc, state: state
        )
        let engine = ExpressionEngine()
        XCTAssertEqual(
            engine.evaluate("state.glassesChangedAt", context: context), .date(changed)
        )
    }

    func testNilStateIsEmptyObject() throws {
        let context = WidgetContext.make(design: try sampleDesign(), now: now, timeZone: utc)
        XCTAssertEqual(try XCTUnwrap(context.values["state"]), .object([:]))
        let engine = ExpressionEngine()
        XCTAssertEqual(engine.evaluate("state.glasses", context: context), .null)
    }

    func healthDesign() throws -> WidgetDesign {
        var design = try sampleDesign()
        design.bindings = Bindings(
            health: HealthBinding(metrics: [.steps, .distance, .sleep])
        )
        return design
    }

    func testHealthOmittedWithoutBinding() throws {
        var design = try healthDesign()
        design.bindings = nil
        let health = HealthData(steps: 8432, distance: 6.2, sleepMinutes: 452)
        let context = WidgetContext.make(
            design: design, now: now, timeZone: utc, health: health
        )
        XCTAssertNil(context.values["health"])
        let engine = ExpressionEngine()
        XCTAssertEqual(engine.evaluate("health.steps", context: context), .null)
    }

    func testHealthOmittedWithoutSnapshot() throws {
        let context = WidgetContext.make(design: try healthDesign(), now: now, timeZone: utc)
        XCTAssertNil(context.values["health"])
        let engine = ExpressionEngine()
        XCTAssertEqual(engine.evaluate("health.steps", context: context), .null)
    }

    func testHealthFieldsWithBindingAndData() throws {
        let health = HealthData(
            steps: 8432,
            distance: 6.2,
            sleepMinutes: 452,
            sleepAverageMinutes: 438,
            sleepLabel: "7h 32m"
        )
        let context = WidgetContext.make(
            design: try healthDesign(), now: now, timeZone: utc, health: health
        )
        let values = try XCTUnwrap(context.values["health"])
        XCTAssertEqual(objectField(values, "steps"), .number(8432))
        XCTAssertEqual(objectField(values, "distance"), .number(6.2))
        XCTAssertEqual(objectField(values, "sleepMinutes"), .number(452))
        XCTAssertEqual(objectField(values, "sleepAverageMinutes"), .number(438))
        XCTAssertEqual(objectField(values, "sleepLabel"), .string("7h 32m"))
    }

    func testHealthStepsOnlyBindingFiltersSleepAndDistanceFields() throws {
        var design = try sampleDesign()
        design.bindings = Bindings(health: HealthBinding(metrics: [.steps]))
        let health = HealthData(
            steps: 8432,
            distance: 6.2,
            sleepMinutes: 452,
            sleepAverageMinutes: 438,
            sleepLabel: "7h 32m"
        )
        let context = WidgetContext.make(
            design: design, now: now, timeZone: utc, health: health
        )
        let values = try XCTUnwrap(context.values["health"])
        XCTAssertEqual(objectField(values, "steps"), .number(8432))
        XCTAssertNil(objectField(values, "distance"))
        XCTAssertNil(objectField(values, "sleepMinutes"))
        XCTAssertNil(objectField(values, "sleepAverageMinutes"))
        XCTAssertNil(objectField(values, "sleepLabel"))
        let engine = ExpressionEngine()
        XCTAssertEqual(engine.evaluate("health.sleepMinutes", context: context), .null)
        XCTAssertEqual(engine.evaluate("health.sleepLabel", context: context), .null)
    }

    func testHealthAllNilFieldsEvaluateToNull() throws {
        let context = WidgetContext.make(
            design: try healthDesign(), now: now, timeZone: utc, health: HealthData()
        )
        XCTAssertNotNil(context.values["health"])
        let engine = ExpressionEngine()
        XCTAssertEqual(engine.evaluate("health.steps", context: context), .null)
        XCTAssertEqual(engine.evaluate("health.sleepLabel", context: context), .null)
    }

    func testHealthNilFieldOmitted() throws {
        let health = HealthData(sleepMinutes: 452, sleepLabel: "7h 32m")
        let context = WidgetContext.make(
            design: try healthDesign(), now: now, timeZone: utc, health: health
        )
        let values = try XCTUnwrap(context.values["health"])
        XCTAssertNil(objectField(values, "steps"))
        XCTAssertEqual(objectField(values, "sleepMinutes"), .number(452))
        let engine = ExpressionEngine()
        XCTAssertEqual(engine.evaluate("health.steps", context: context), .null)
        XCTAssertEqual(engine.evaluate("health.sleepMinutes", context: context), .number(452))
    }

    func testWaterMindfulAndRingGoalsRideTheirMetrics() throws {
        let health = HealthData(
            steps: 8432,
            waterLiters: 1.5,
            mindfulMinutes: 12,
            moveGoal: 500,
            exerciseGoal: 30,
            standGoal: 12
        )
        var design = try sampleDesign()
        design.bindings = Bindings(health: HealthBinding(metrics: [.water, .mindful, .rings]))
        let context = WidgetContext.make(design: design, now: now, timeZone: utc, health: health)
        let values = try XCTUnwrap(context.values["health"])
        XCTAssertEqual(objectField(values, "waterLiters"), .number(1.5))
        XCTAssertEqual(objectField(values, "mindfulMinutes"), .number(12))
        XCTAssertEqual(objectField(values, "moveGoal"), .number(500))
        XCTAssertEqual(objectField(values, "exerciseGoal"), .number(30))
        XCTAssertEqual(objectField(values, "standGoal"), .number(12))
        XCTAssertNil(objectField(values, "steps"))

        let stepsOnly = WidgetContext.make(
            design: try healthDesign(), now: now, timeZone: utc, health: health
        )
        let stepsValues = try XCTUnwrap(stepsOnly.values["health"])
        for field in ["waterLiters", "mindfulMinutes", "moveGoal", "exerciseGoal", "standGoal"] {
            XCTAssertNil(objectField(stepsValues, field), field)
        }
    }

    func testNewHealthMetricsDecode() throws {
        let json = """
        {
          "version": 1,
          "name": "Rings",
          "bindings": { "health": { "metrics": ["water", "mindful", "rings"] } },
          "layouts": { "small": { "type": "spacer" } }
        }
        """
        let design = try JSONDecoder().decode(WidgetDesign.self, from: Data(json.utf8))
        XCTAssertEqual(design.bindings?.health?.metrics, [.water, .mindful, .rings])
    }

    func focusDesign() throws -> WidgetDesign {
        let json = """
        {
          "version": 1,
          "name": "Focus",
          "bindings": { "focus": {} },
          "layouts": { "small": { "type": "spacer" } }
        }
        """
        return try JSONDecoder().decode(WidgetDesign.self, from: Data(json.utf8))
    }

    func testFocusBindingDecodesAndRejectsKeys() throws {
        XCTAssertNotNil(try focusDesign().bindings?.focus)
        let bad = """
        {
          "version": 1,
          "name": "Focus",
          "bindings": { "focus": { "mode": "work" } },
          "layouts": { "small": { "type": "spacer" } }
        }
        """
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: Data(bad.utf8)))
    }

    func testFocusFieldsWithBindingAndData() throws {
        let context = WidgetContext.make(
            design: try focusDesign(), now: now, timeZone: utc,
            focusData: FocusContextData(isOn: true, status: "ok")
        )
        let engine = ExpressionEngine()
        XCTAssertEqual(engine.evaluate("focus.isOn", context: context), .bool(true))
        XCTAssertEqual(engine.evaluate("focus.status", context: context), .string("ok"))
    }

    func testFocusDeniedHidesIsOn() throws {
        let context = WidgetContext.make(
            design: try focusDesign(), now: now, timeZone: utc,
            focusData: FocusContextData(isOn: true, status: "denied")
        )
        let engine = ExpressionEngine()
        XCTAssertEqual(engine.evaluate("focus.isOn", context: context), .null)
        XCTAssertEqual(engine.evaluate("focus.status", context: context), .string("denied"))
    }

    func testFocusOmittedWithoutBindingOrSnapshot() throws {
        let unbound = WidgetContext.make(
            design: try sampleDesign(), now: now, timeZone: utc,
            focusData: FocusContextData(isOn: true, status: "ok")
        )
        XCTAssertNil(unbound.values["focus"])
        let noSnapshot = WidgetContext.make(design: try focusDesign(), now: now, timeZone: utc)
        XCTAssertNil(noSnapshot.values["focus"])
    }

    func screenTimeDesign() throws -> WidgetDesign {
        let json = """
        {
          "version": 1,
          "name": "Screen Time",
          "bindings": { "screenTime": {} },
          "layouts": { "small": { "type": "spacer" } }
        }
        """
        return try JSONDecoder().decode(WidgetDesign.self, from: Data(json.utf8))
    }

    func testScreenTimeBindingDecodesAndRejectsKeys() throws {
        XCTAssertNotNil(try screenTimeDesign().bindings?.screenTime)
        let bad = """
        {
          "version": 1,
          "name": "Screen Time",
          "bindings": { "screenTime": { "day": "yesterday" } },
          "layouts": { "small": { "type": "spacer" } }
        }
        """
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: Data(bad.utf8)))
    }

    func testScreenTimeFieldsWithBindingAndData() throws {
        let context = WidgetContext.make(
            design: try screenTimeDesign(), now: now, timeZone: utc,
            screenTimeData: ScreenTimeContextData(minutes: 95, label: "Social", status: "ok")
        )
        let engine = ExpressionEngine()
        XCTAssertEqual(engine.evaluate("screenTime.minutes", context: context), .number(95))
        XCTAssertEqual(engine.evaluate("screenTime.label", context: context), .string("Social"))
        XCTAssertEqual(engine.evaluate("screenTime.status", context: context), .string("ok"))
    }

    func testScreenTimeDeniedHidesMinutesButKeepsLabel() throws {
        let context = WidgetContext.make(
            design: try screenTimeDesign(), now: now, timeZone: utc,
            screenTimeData: ScreenTimeContextData(minutes: 40, label: "Games", status: "denied")
        )
        let engine = ExpressionEngine()
        XCTAssertEqual(engine.evaluate("screenTime.minutes", context: context), .null)
        XCTAssertEqual(engine.evaluate("screenTime.label", context: context), .string("Games"))
        XCTAssertEqual(engine.evaluate("screenTime.status", context: context), .string("denied"))
    }

    func testScreenTimeOmittedWithoutBindingOrSnapshot() throws {
        let unbound = WidgetContext.make(
            design: try sampleDesign(), now: now, timeZone: utc,
            screenTimeData: ScreenTimeContextData(minutes: 5, status: "ok")
        )
        XCTAssertNil(unbound.values["screenTime"])
        let noSnapshot = WidgetContext.make(design: try screenTimeDesign(), now: now, timeZone: utc)
        XCTAssertNil(noSnapshot.values["screenTime"])
    }

    func homeDesign() throws -> WidgetDesign {
        let json = """
        {
          "version": 1,
          "name": "Home",
          "bindings": { "home": {} },
          "layouts": { "small": { "type": "spacer" } }
        }
        """
        return try JSONDecoder().decode(WidgetDesign.self, from: Data(json.utf8))
    }

    func testHomeBindingDecodesAndRejectsKeys() throws {
        XCTAssertNotNil(try homeDesign().bindings?.home)
        let bad = """
        {
          "version": 1,
          "name": "Home",
          "bindings": { "home": { "room": "Kitchen" } },
          "layouts": { "small": { "type": "spacer" } }
        }
        """
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: Data(bad.utf8)))
    }

    func testHomeFieldsWithBindingAndData() throws {
        let context = WidgetContext.make(
            design: try homeDesign(), now: now, timeZone: utc,
            homeData: HomeContextData(
                name: "Home",
                items: [
                    HomeItemContextData(name: "Lamp", room: "Living", kind: "light", value: .string("on")),
                    HomeItemContextData(name: "Sensor", kind: "temperature", value: .number(21.5)),
                    HomeItemContextData(name: "Hub", kind: "other"),
                ],
                lightsOn: 1,
                temperature: 21.5,
                status: "ok"
            )
        )
        let engine = ExpressionEngine()
        XCTAssertEqual(engine.evaluate("home.status", context: context), .string("ok"))
        XCTAssertEqual(engine.evaluate("home.name", context: context), .string("Home"))
        XCTAssertEqual(engine.evaluate("home.items[0].value", context: context), .string("on"))
        XCTAssertEqual(engine.evaluate("home.items[0].room", context: context), .string("Living"))
        XCTAssertEqual(engine.evaluate("home.items[1].value", context: context), .number(21.5))
        XCTAssertEqual(engine.evaluate("home.items[1].room", context: context), .null)
        XCTAssertEqual(engine.evaluate("home.items[2].value", context: context), .null)
        XCTAssertEqual(engine.evaluate("home.lightsOn", context: context), .number(1))
        XCTAssertEqual(engine.evaluate("home.temperature", context: context), .number(21.5))
    }

    func testHomeItemsCappedAtTwelve() throws {
        let items = (0..<15).map { HomeItemContextData(name: "Light \($0)", kind: "light", value: .string("off")) }
        let context = WidgetContext.make(
            design: try homeDesign(), now: now, timeZone: utc,
            homeData: HomeContextData(items: items, status: "ok")
        )
        guard case .object(let fields)? = context.values["home"],
              case .array(let array)? = fields["items"]
        else { return XCTFail("home.items must be an array") }
        XCTAssertEqual(array.count, HomeContextData.maxItems)
        XCTAssertEqual(fields["lightsOn"], .number(0))
        XCTAssertNil(fields["temperature"])
    }

    func testHomeDeniedHidesEverythingButStatus() throws {
        let context = WidgetContext.make(
            design: try homeDesign(), now: now, timeZone: utc,
            homeData: HomeContextData(
                name: "Home", items: [HomeItemContextData(name: "Lamp", kind: "light")],
                lightsOn: 1, temperature: 20, status: "denied"
            )
        )
        guard case .object(let fields)? = context.values["home"] else { return XCTFail("home must be an object") }
        XCTAssertEqual(fields, ["status": .string("denied")])
    }

    func testHomeOmittedWithoutBindingOrSnapshot() throws {
        let unbound = WidgetContext.make(
            design: try sampleDesign(), now: now, timeZone: utc,
            homeData: HomeContextData(status: "ok")
        )
        XCTAssertNil(unbound.values["home"])
        let noSnapshot = WidgetContext.make(design: try homeDesign(), now: now, timeZone: utc)
        XCTAssertNil(noSnapshot.values["home"])
    }

    func musicDesign(mode: String = "recent") throws -> WidgetDesign {
        let json = """
        {
          "version": 1,
          "name": "Music",
          "bindings": { "music": { "mode": "\(mode)" } },
          "layouts": { "small": { "type": "spacer" } }
        }
        """
        return try JSONDecoder().decode(WidgetDesign.self, from: Data(json.utf8))
    }

    func testMusicBindingDecodesModesAndRejectsBadInput() throws {
        XCTAssertEqual(try musicDesign().bindings?.music, MusicBinding(mode: "recent"))
        XCTAssertEqual(try musicDesign(mode: "heavyRotation").bindings?.music?.mode, "heavyRotation")
        XCTAssertThrowsError(try musicDesign(mode: "library"), "an unknown mode must not decode")
        for bindingJSON in [#"{}"#, #"{ "mode": "recent", "limit": 5 }"#, #"{ "mode": 1 }"#] {
            let bad = """
            {
              "version": 1,
              "name": "Music",
              "bindings": { "music": \(bindingJSON) },
              "layouts": { "small": { "type": "spacer" } }
            }
            """
            XCTAssertThrowsError(
                try JSONDecoder().decode(WidgetDesign.self, from: Data(bad.utf8)), bindingJSON
            )
        }
    }

    func testMusicFieldsWithBindingAndData() throws {
        let context = WidgetContext.make(
            design: try musicDesign(), now: now, timeZone: utc,
            musicData: MusicContextData(
                items: [
                    MusicItemContextData(title: "Song A", artist: "Artist A", album: "Album A"),
                    MusicItemContextData(title: "Song B"),
                ],
                status: "ok"
            )
        )
        let engine = ExpressionEngine()
        XCTAssertEqual(engine.evaluate("music.status", context: context), .string("ok"))
        XCTAssertEqual(engine.evaluate("music.latest.title", context: context), .string("Song A"))
        XCTAssertEqual(engine.evaluate("music.latest.artist", context: context), .string("Artist A"))
        XCTAssertEqual(engine.evaluate("music.items[1].title", context: context), .string("Song B"))
        XCTAssertEqual(engine.evaluate("music.items[1].artist", context: context), .null)
    }

    func testMusicItemsCappedAtTen() throws {
        let items = (0..<14).map { MusicItemContextData(title: "Song \($0)") }
        let context = WidgetContext.make(
            design: try musicDesign(), now: now, timeZone: utc,
            musicData: MusicContextData(items: items, status: "ok")
        )
        guard case .object(let fields)? = context.values["music"],
              case .array(let array)? = fields["items"]
        else { return XCTFail("music.items must be an array") }
        XCTAssertEqual(array.count, MusicContextData.maxItems)
    }

    func testMusicDeniedHidesItemsAndLatest() throws {
        let context = WidgetContext.make(
            design: try musicDesign(), now: now, timeZone: utc,
            musicData: MusicContextData(items: [MusicItemContextData(title: "Song A")], status: "denied")
        )
        let engine = ExpressionEngine()
        XCTAssertEqual(engine.evaluate("music.status", context: context), .string("denied"))
        XCTAssertEqual(engine.evaluate("music.items", context: context), .null)
        XCTAssertEqual(engine.evaluate("music.latest", context: context), .null)
    }

    func testMusicOkWithNoSongsHasEmptyItemsAndNoLatest() throws {
        let context = WidgetContext.make(
            design: try musicDesign(), now: now, timeZone: utc,
            musicData: MusicContextData(items: [], status: "ok")
        )
        let engine = ExpressionEngine()
        XCTAssertEqual(engine.evaluate("music.items", context: context), .array([]))
        XCTAssertEqual(engine.evaluate("music.latest", context: context), .null)
    }

    func testMusicOmittedWithoutBindingOrSnapshot() throws {
        let unbound = WidgetContext.make(
            design: try sampleDesign(), now: now, timeZone: utc,
            musicData: MusicContextData(items: [MusicItemContextData(title: "Song A")], status: "ok")
        )
        XCTAssertNil(unbound.values["music"])
        let noSnapshot = WidgetContext.make(design: try musicDesign(), now: now, timeZone: utc)
        XCTAssertNil(noSnapshot.values["music"])
    }

    func webDesign() throws -> WidgetDesign {
        var design = try sampleDesign()
        design.bindings = Bindings(web: WebBinding(
            url: "https://example.com/prices.json",
            mappings: ["price": "data.price", "bid": "items[0].bid"],
            refreshMinutes: 30
        ))
        return design
    }

    func webValues() -> [String: JSONValue] {
        [
            "price": .number(42.5),
            "bid": .number(101.25),
            "secret": .string("not bound"),
        ]
    }

    func testWebFieldsWithBindingAndData() throws {
        let context = WidgetContext.make(
            design: try webDesign(), now: now, timeZone: utc, web: webValues()
        )
        let values = try XCTUnwrap(context.values["web"])
        XCTAssertEqual(objectField(values, "price"), .number(42.5))
        XCTAssertEqual(objectField(values, "bid"), .number(101.25))
        // An alias in the snapshot that the binding never mapped is dropped.
        XCTAssertNil(objectField(values, "secret"))
        let engine = ExpressionEngine()
        XCTAssertEqual(engine.evaluate("web.price", context: context), .number(42.5))
        XCTAssertEqual(engine.evaluate("web.secret", context: context), .null)
    }

    func testWebOmittedWithoutBinding() throws {
        var design = try webDesign()
        design.bindings = nil
        let context = WidgetContext.make(
            design: design, now: now, timeZone: utc, web: webValues()
        )
        XCTAssertNil(context.values["web"])
        let engine = ExpressionEngine()
        XCTAssertEqual(engine.evaluate("web.price", context: context), .null)
    }

    func testWebOmittedWithoutValues() throws {
        let context = WidgetContext.make(design: try webDesign(), now: now, timeZone: utc)
        XCTAssertNil(context.values["web"])
        let engine = ExpressionEngine()
        XCTAssertEqual(engine.evaluate("web.price", context: context), .null)
    }

    func testWebBoundAliasMissingFromSnapshotEvaluatesToNull() throws {
        let context = WidgetContext.make(
            design: try webDesign(), now: now, timeZone: utc,
            web: ["price": .number(42.5)]
        )
        let values = try XCTUnwrap(context.values["web"])
        XCTAssertEqual(objectField(values, "price"), .number(42.5))
        XCTAssertNil(objectField(values, "bid"))
        let engine = ExpressionEngine()
        XCTAssertEqual(engine.evaluate("web.bid", context: context), .null)
    }
}
