// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "WidgetCore",
    platforms: [.iOS(.v17)],
    products: [.library(name: "WidgetCore", targets: ["WidgetCore"])],
    targets: [
        .target(
            name: "WidgetCore",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .testTarget(
            name: "WidgetCoreTests",
            dependencies: ["WidgetCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
