// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "WidgetCore",
    platforms: [.iOS(.v17)],
    products: [.library(name: "WidgetCore", targets: ["WidgetCore"])],
    dependencies: [
        .package(path: "../SharedStore"),
    ],
    targets: [
        .target(
            name: "WidgetCore",
            dependencies: ["SharedStore"],
            // Built from pen/ by `npm run build-pen`.
            resources: [.copy("Resources/pen.js")],
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .testTarget(
            name: "WidgetCoreTests",
            dependencies: ["WidgetCore", "SharedStore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
