// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "TelemetryKit",
    platforms: [.iOS(.v17)],
    products: [.library(name: "TelemetryKit", targets: ["TelemetryKit"])],
    dependencies: [
        // PostHog 4 renamed PostHogConfig(apiKey:host:) to init(projectToken:host:).
        .package(url: "https://github.com/PostHog/posthog-ios.git", "4.0.0"..<"5.0.0"),
    ],
    targets: [
        .target(
            name: "TelemetryKit",
            dependencies: [.product(name: "PostHog", package: "posthog-ios")],
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .testTarget(name: "TelemetryKitTests", dependencies: ["TelemetryKit"]),
    ]
)
