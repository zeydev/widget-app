#!/usr/bin/env bash
# Integration branch only. Exercise the actual plan rules without the iOS RevenueCat SDK.
set -euo pipefail
work=$(mktemp -d)
src=Packages/BillingKit/Sources/BillingKit
tests=Packages/BillingKit/Tests/BillingKitTests
target="$work/Sources/BillingKit"
suite="$work/Tests/BillingKitTests"
mkdir -p "$target" "$suite"
cat > "$work/Package.swift" <<'SWIFT'
// swift-tools-version: 5.10
import PackageDescription
let package = Package(name: "BillingKit", targets: [
    .target(name: "BillingKit", swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]),
    .testTarget(name: "BillingKitTests", dependencies: ["BillingKit"])
])
SWIFT
cp "$src"/{PlanNotice,PlanState,PlanVerification,TrialPeriod,TrialReminderCoordinator,BuildAllowance,HeldBuild}.swift "$target/"
{ echo 'import Foundation'; sed -n '/^public struct EntitlementStatus:/,/^}/p' "$src/BillingService.swift"; } > "$target/EntitlementStatus.swift"
cp "$tests"/{BuildAllowance,HeldBuild,PlanNotice,PlanState,PlanVerification,TrialReminderCoordinator}Tests.swift "$suite/"
# Linux XCTest discovery needs async entry points for @MainActor classes.
sed -i -E '/func test.*\(\) async/!s/(func test[A-Za-z0-9_]+\(\))/\1 async/' "$suite"/{PlanNotice,PlanVerification,TrialReminderCoordinator}Tests.swift
docker run --rm -v "$work:/w" -w /w swift:6.2-noble swift test 2>&1 | tee "$work/test.log"
grep -q 'Executed 90 tests, with 0 failures' "$work/test.log"
