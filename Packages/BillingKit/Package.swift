// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "BillingKit",
    platforms: [.iOS(.v17)],
    products: [.library(name: "BillingKit", targets: ["BillingKit"])],
    dependencies: [
        .package(url: "https://github.com/RevenueCat/purchases-ios-spm.git", from: "5.108.1"),
    ],
    targets: [
        .target(
            name: "BillingKit",
            dependencies: [.product(name: "RevenueCat", package: "purchases-ios-spm")],
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .testTarget(name: "BillingKitTests", dependencies: ["BillingKit"]),
    ]
)
