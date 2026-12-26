import Foundation
import XCTest
@testable import TelemetryKit

/// Spy sink. Records every call `Telemetry` makes, in order, without
/// touching the real PostHog SDK. `@MainActor` like the protocol it
/// conforms to; `Telemetry` only calls it from there, and the tests
/// read its recordings from the main actor too.
@MainActor
private final class SpyTelemetrySink: TelemetrySink {
    private let lock = NSLock()
    private var callLog: [String] = []
    private var setupValues: [(apiKey: String, host: String)] = []
    private var identifiedValues: [String] = []
    private var capturedEventValues: [(name: String, properties: [String: Any])] = []
    private var capturedExceptionValues: [(error: Error, properties: [String: Any]?)] = []

    var calls: [String] {
        lock.lock()
        defer { lock.unlock() }
        return callLog
    }

    var setups: [(apiKey: String, host: String)] {
        lock.lock()
        defer { lock.unlock() }
        return setupValues
    }

    var identifiedIds: [String] {
        lock.lock()
        defer { lock.unlock() }
        return identifiedValues
    }

    var capturedEvents: [(name: String, properties: [String: Any])] {
        lock.lock()
        defer { lock.unlock() }
        return capturedEventValues
    }

    var capturedExceptions: [(error: Error, properties: [String: Any]?)] {
        lock.lock()
        defer { lock.unlock() }
        return capturedExceptionValues
    }

    func setup(apiKey: String, host: String) {
        lock.lock()
        defer { lock.unlock() }
        callLog.append("setup")
        setupValues.append((apiKey: apiKey, host: host))
    }

    func optIn() {
        lock.lock()
        defer { lock.unlock() }
        callLog.append("optIn")
    }

    func optOut() {
        lock.lock()
        defer { lock.unlock() }
        callLog.append("optOut")
    }

    func identify(_ distinctId: String) {
        lock.lock()
        defer { lock.unlock() }
        callLog.append("identify:\(distinctId)")
        identifiedValues.append(distinctId)
    }

    func reset() {
        lock.lock()
        defer { lock.unlock() }
        callLog.append("reset")
    }

    func capture(_ event: String, properties: [String: Any]) {
        lock.lock()
        defer { lock.unlock() }
        callLog.append("capture:\(event)")
        capturedEventValues.append((name: event, properties: properties))
    }

    func captureException(_ error: Error, properties: [String: Any]?) {
        lock.lock()
        defer { lock.unlock() }
        callLog.append("captureException")
        capturedExceptionValues.append((error: error, properties: properties))
    }
}

/// Test events, shaped like the app's enum: fixed names, fixed typed
/// properties, nothing free-form.
private enum TestEvent: TelemetryEvent {
    case itemCreated(kind: String)
    case repCompleted(minutes: Int, personalRecord: Bool)

    var name: String {
        switch self {
        case .itemCreated: "item_created"
        case .repCompleted: "rep_completed"
        }
    }

    var properties: [String: TelemetryValue] {
        switch self {
        case .itemCreated(let kind):
            ["kind": .string(kind)]
        case .repCompleted(let minutes, let personalRecord):
            ["minutes": .int(minutes), "is_personal_record": .bool(personalRecord)]
        }
    }
}

/// Conformer that relies on the protocol extension's default empty
/// properties.
private struct BareEvent: TelemetryEvent {
    let name = "bare_event"
}

@MainActor
final class TelemetryConsentGateTests: XCTestCase {
    /// Fresh state + spy per test. Installing at the start of each test
    /// (rather than in `setUp`) keeps isolation explicit and order-free:
    /// `Telemetry` state is process-wide statics.
    private func installSpy() -> SpyTelemetrySink {
        let spy = SpyTelemetrySink()
        Telemetry.resetForTesting(sink: spy)
        return spy
    }

    private func configureTelemetry() {
        Telemetry.configure(apiKey: "test-key", host: "https://example.com")
    }

    func testSillVisitsAndMetricsRespectConsentWithoutBackfill() {
        let spy = installSpy()
        configureTelemetry()
        Telemetry.capture(SillScreen.welcome)
        Telemetry.capture(SillMetric.checkout(.yearly))
        XCTAssertTrue(spy.capturedEvents.isEmpty)
        Telemetry.identify(userId: "sill_test")
        Telemetry.setConsent(true)
        Telemetry.capture(SillScreen.settings)
        Telemetry.capture(SillMetric.build(size: .medium, editing: false))
        Telemetry.setConsent(false)
        Telemetry.capture(SillScreen.library)
        Telemetry.capture(SillEvent.widgetSaved)
        XCTAssertEqual(spy.capturedEvents.map { $0.name }, ["$screen", "widget_build_requested"])
        XCTAssertEqual(spy.capturedEvents.first?.properties["$screen_name"] as? String, "settings")
    }

    private func configureWithConsent() {
        configureTelemetry()
        Telemetry.setConsent(true)
    }

    /// `TelemetryValue.raw` boxes values as `Any`; recover the exact case
    /// by dynamic type instead of `as? Bool`/`as? Int`, which NSNumber
    /// bridging makes ambiguous.
    private func decodedProperties(_ properties: [String: Any]) -> [String: TelemetryValue] {
        properties.mapValues { value in
            if type(of: value) == Bool.self { return .bool(value as! Bool) }
            if type(of: value) == Int.self { return .int(value as! Int) }
            if type(of: value) == String.self { return .string(value as! String) }
            XCTFail("unexpected property type \(type(of: value))")
            return .string("\(value)")
        }
    }

    // MARK: Consent gate

    func testCaptureBeforeConfigureSendsNothing() {
        let spy = installSpy()
        Telemetry.setConsent(true)
        Telemetry.capture(TestEvent.repCompleted(minutes: 25, personalRecord: true))
        XCTAssertEqual(spy.calls, [])
        XCTAssertTrue(spy.capturedEvents.isEmpty)
        XCTAssertFalse(Telemetry.isEnabled)
    }

    func testCaptureErrorBeforeConfigureSendsNothing() {
        let spy = installSpy()
        Telemetry.setConsent(true)
        Telemetry.capture(error: CrashReport(exceptionType: "EXC_CRASH(10)", signal: "SIGSEGV(11)", terminationReason: "Abort trap"))
        XCTAssertEqual(spy.calls, [])
        XCTAssertTrue(spy.capturedExceptions.isEmpty)
    }

    func testCaptureWithConsentOffSendsNothing() {
        let spy = installSpy()
        configureTelemetry()
        XCTAssertEqual(spy.calls, ["setup", "optOut"])
        XCTAssertFalse(Telemetry.isEnabled)

        Telemetry.capture(TestEvent.itemCreated(kind: "widget"))
        Telemetry.capture(error: CrashReport(exceptionType: "EXC_CRASH(10)", signal: "SIGSEGV(11)", terminationReason: "Abort trap"))
        XCTAssertTrue(spy.capturedEvents.isEmpty)
        XCTAssertTrue(spy.capturedExceptions.isEmpty)
        XCTAssertEqual(spy.calls, ["setup", "optOut"])
    }

    func testCaptureWithConsentOnSendsEnumEventNameAndTypedProperties() {
        let spy = installSpy()
        configureWithConsent()
        XCTAssertTrue(Telemetry.isEnabled)

        Telemetry.capture(TestEvent.repCompleted(minutes: 25, personalRecord: true))

        XCTAssertEqual(spy.capturedEvents.count, 1)
        XCTAssertEqual(spy.capturedEvents.first?.name, "rep_completed")
        guard let event = spy.capturedEvents.first else { return XCTFail("expected one captured event") }
        XCTAssertEqual(
            decodedProperties(event.properties),
            ["minutes": .int(25), "is_personal_record": .bool(true)]
        )
        XCTAssertEqual(spy.calls.last, "capture:rep_completed")
    }

    func testCaptureWithConsentOnSendsEachEnumCaseWithItsOwnNameAndProperties() {
        let spy = installSpy()
        configureWithConsent()

        Telemetry.capture(TestEvent.itemCreated(kind: "widget"))
        Telemetry.capture(BareEvent())

        XCTAssertEqual(spy.capturedEvents.map { $0.name }, ["item_created", "bare_event"])
        guard spy.capturedEvents.count == 2 else { return XCTFail("expected two captured events") }
        XCTAssertEqual(decodedProperties(spy.capturedEvents[0].properties), ["kind": .string("widget")])
        XCTAssertTrue(spy.capturedEvents[1].properties.isEmpty)
    }

    func testCaptureAfterConsentRevokedSendsNothing() {
        let spy = installSpy()
        configureWithConsent()
        Telemetry.capture(TestEvent.itemCreated(kind: "widget"))
        XCTAssertEqual(spy.capturedEvents.count, 1)

        Telemetry.setConsent(false)
        XCTAssertFalse(Telemetry.isEnabled)
        Telemetry.capture(TestEvent.itemCreated(kind: "widget"))
        Telemetry.capture(error: CrashReport(exceptionType: "EXC_CRASH(10)", signal: "SIGSEGV(11)", terminationReason: "Abort trap"))

        XCTAssertEqual(spy.capturedEvents.count, 1)
        XCTAssertTrue(spy.capturedExceptions.isEmpty)
        XCTAssertEqual(spy.calls.last, "optOut")
    }

    func testCaptureErrorWithConsentOnForwardsErrorAndProperties() {
        let spy = installSpy()
        configureWithConsent()
        let report = CrashReport(exceptionType: "EXC_CRASH(10)", signal: "SIGSEGV(11)", terminationReason: "Abort trap: 6")

        Telemetry.capture(error: report, properties: report.properties)

        XCTAssertEqual(spy.capturedExceptions.count, 1)
        guard let captured = spy.capturedExceptions.first else { return XCTFail("expected one captured exception") }
        XCTAssertEqual(captured.error as? CrashReport, report)
        XCTAssertEqual(captured.properties?.count, 3)
        XCTAssertEqual(captured.properties?["crash_exception_type"] as? String, "EXC_CRASH(10)")
        XCTAssertEqual(captured.properties?["crash_signal"] as? String, "SIGSEGV(11)")
        XCTAssertEqual(captured.properties?["crash_termination_reason"] as? String, "Abort trap: 6")
        XCTAssertEqual(spy.calls.last, "captureException")
    }

    // MARK: Configure

    func testConfigureWithEmptyKeyLeavesTelemetryOff() {
        let spy = installSpy()
        Telemetry.configure(apiKey: "   ", host: "https://example.com")
        Telemetry.setConsent(true)
        Telemetry.capture(TestEvent.itemCreated(kind: "widget"))
        XCTAssertEqual(spy.calls, [])
        XCTAssertFalse(Telemetry.isEnabled)
    }

    func testConfigureWithEmptyHostLeavesTelemetryOff() {
        let spy = installSpy()
        Telemetry.configure(apiKey: "test-key", host: "   ")
        Telemetry.setConsent(true)
        Telemetry.capture(TestEvent.itemCreated(kind: "widget"))
        XCTAssertEqual(spy.calls, [])
        XCTAssertFalse(Telemetry.isEnabled)
    }

    func testConfigureTrimsKeyAndHost() {
        let spy = installSpy()
        let trimmedKey = ["test", "key"].joined(separator: "-")
        let paddedKey = "  " + trimmedKey + "  "
        let paddedHost = "  https://example.com  "
        Telemetry.configure(apiKey: paddedKey, host: paddedHost)
        XCTAssertEqual(spy.setups.count, 1)
        XCTAssertEqual(spy.setups.first?.apiKey, "test-key")
        XCTAssertEqual(spy.setups.first?.host, "https://example.com")
    }

    func testSecondConfigureIsIgnored() {
        let spy = installSpy()
        configureTelemetry()
        Telemetry.configure(apiKey: "other-key", host: "https://other.example.com")
        XCTAssertEqual(spy.setups.count, 1)
        XCTAssertEqual(spy.setups.first?.apiKey, "test-key")
        XCTAssertEqual(spy.calls, ["setup", "optOut"])
    }

    func testConsentGrantedBeforeConfigureIsAppliedAtConfigure() {
        let spy = installSpy()
        Telemetry.setConsent(true)
        XCTAssertEqual(spy.calls, [])
        configureTelemetry()
        XCTAssertEqual(spy.calls, ["setup", "optIn"])
        XCTAssertTrue(Telemetry.isEnabled)
    }

    func testSetConsentBeforeConfigureSendsNothingToSink() {
        let spy = installSpy()
        Telemetry.setConsent(true)
        Telemetry.setConsent(false)
        Telemetry.setConsent(true)
        XCTAssertEqual(spy.calls, [])
        configureTelemetry()
        XCTAssertEqual(spy.calls, ["setup", "optIn"])
    }

    // MARK: Identify / clear

    func testIdentifyWithConsentOnSendsDistinctId() {
        let spy = installSpy()
        configureWithConsent()
        Telemetry.identify(userId: "user-1")
        XCTAssertEqual(spy.identifiedIds, ["user-1"])
        XCTAssertEqual(spy.calls.last, "identify:user-1")
    }

    func testIdentifyWithConsentOffIsHeldUntilOptIn() {
        let spy = installSpy()
        configureTelemetry()
        Telemetry.identify(userId: "user-1")
        XCTAssertEqual(spy.calls, ["setup", "optOut"])
        XCTAssertTrue(spy.identifiedIds.isEmpty)

        Telemetry.setConsent(true)
        XCTAssertEqual(spy.calls, ["setup", "optOut", "optIn", "identify:user-1"])
        XCTAssertEqual(spy.identifiedIds, ["user-1"])

        Telemetry.capture(TestEvent.itemCreated(kind: "widget"))
        XCTAssertEqual(spy.capturedEvents.count, 1)
    }

    func testIdentifyBeforeConfigureIsAppliedAtConfigureWithConsent() {
        let spy = installSpy()
        Telemetry.identify(userId: "user-1")
        Telemetry.setConsent(true)
        XCTAssertEqual(spy.calls, [])
        configureTelemetry()
        XCTAssertEqual(spy.calls, ["setup", "optIn", "identify:user-1"])
        XCTAssertEqual(spy.identifiedIds, ["user-1"])
    }

    func testIdentifyNilResetsReappliesConsentAndClearsStoredId() {
        let spy = installSpy()
        configureWithConsent()
        Telemetry.identify(userId: "user-1")
        Telemetry.identify(userId: nil)
        XCTAssertEqual(
            spy.calls,
            ["setup", "optOut", "optIn", "identify:user-1", "reset", "optIn"]
        )

        // The cleared id must not resume on a later opt-in.
        Telemetry.setConsent(false)
        Telemetry.setConsent(true)
        XCTAssertEqual(spy.identifiedIds, ["user-1"])
        XCTAssertEqual(
            spy.calls,
            ["setup", "optOut", "optIn", "identify:user-1", "reset", "optIn", "optOut", "optIn"]
        )
    }

    func testIdentifyNilWithConsentOffResetsReappliesOptOutAndClearsStoredId() {
        let spy = installSpy()
        configureTelemetry()
        Telemetry.identify(userId: "user-1")
        Telemetry.identify(userId: nil)
        XCTAssertEqual(spy.calls, ["setup", "optOut", "reset", "optOut"])

        Telemetry.setConsent(true)
        XCTAssertEqual(spy.calls, ["setup", "optOut", "reset", "optOut", "optIn"])
        XCTAssertTrue(spy.identifiedIds.isEmpty)
    }

    func testOptInWithoutStoredIdentifySendsNoIdentify() {
        let spy = installSpy()
        configureTelemetry()
        Telemetry.setConsent(true)
        XCTAssertEqual(spy.calls, ["setup", "optOut", "optIn"])
        XCTAssertTrue(spy.identifiedIds.isEmpty)
    }
}

final class CrashReportTests: XCTestCase {
    func testErrorDescriptionSummarizesTheThreeFields() {
        let report = CrashReport(exceptionType: "EXC_CRASH(10)", signal: "SIGSEGV(11)", terminationReason: "Abort trap: 6")
        XCTAssertEqual(report.errorDescription, "Crash EXC_CRASH(10) SIGSEGV(11) Abort trap: 6")
    }

    func testPropertiesExposeOnlyTheThreeFixedFields() {
        let report = CrashReport(exceptionType: "EXC_CRASH(10)", signal: "SIGSEGV(11)", terminationReason: "Abort trap: 6")
        let properties = report.properties
        XCTAssertEqual(properties.count, 3)
        XCTAssertEqual(properties["crash_exception_type"] as? String, "EXC_CRASH(10)")
        XCTAssertEqual(properties["crash_signal"] as? String, "SIGSEGV(11)")
        XCTAssertEqual(properties["crash_termination_reason"] as? String, "Abort trap: 6")
    }
}
