#!/usr/bin/env bash
# Test the same plan and event rules the app uses, without Apple SDKs.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
mkdir -p "$work"/{Sources,Tests}/{BillingKit,TelemetryKit}
cat > "$work/Package.swift" <<'SWIFT'
// swift-tools-version: 5.10
import PackageDescription
let package = Package(name: "SillRules", targets: [
    .target(name: "BillingKit"),
    .target(name: "TelemetryKit"),
    .testTarget(name: "BillingKitTests", dependencies: ["BillingKit"], path: "Tests/BillingKit"),
    .testTarget(name: "TelemetryKitTests", dependencies: ["TelemetryKit"], path: "Tests/TelemetryKit")
])
SWIFT
cp Packages/BillingKit/Sources/BillingKit/{BillingRules,PlanNotice,PlanState,PlanVerification,TrialPeriod,TrialReminderCoordinator,BuildAllowance,HeldBuild,PaywallPlan}.swift "$work/Sources/BillingKit/"
cp Packages/BillingKit/Tests/BillingKitTests/{BuildAllowance,HeldBuild,PlanNotice,PlanState,PlanVerification,TrialReminderCoordinator,SubscriptionAccess,PaywallPlan}Tests.swift "$work/Tests/BillingKit/"
cp Packages/TelemetryKit/Sources/TelemetryKit/{TelemetryEvent,SillEvent}.swift "$work/Sources/TelemetryKit/"
cp Packages/TelemetryKit/Tests/TelemetryKitTests/SillEventTests.swift "$work/Tests/TelemetryKit/"
# Linux XCTest discovers @MainActor test methods through async entry points.
sed -i -E '/func test.*\(\) async/!s/(func test[A-Za-z0-9_]+\(\))/\1 async/' "$work"/Tests/BillingKit/{PlanNotice,PlanVerification,TrialReminderCoordinator}Tests.swift
# Parse the app wiring too. This checks syntax only, not iOS SDK types.
docker run --rm -v "$work:/w" -v "$PWD:/repo:ro" -w /w swift:6.2-noble bash -ec '
  swiftc -frontend -parse /repo/App/*.swift /repo/SillUITests/*.swift
  swift test
' 2>&1 | tee "$work/test.log"
for suite in SubscriptionAccessTests PlanStateTests PaywallPlanTests SillEventTests; do
  grep -q "$suite' passed" "$work/test.log"
done
