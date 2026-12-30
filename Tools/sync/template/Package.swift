// swift-tools-version: 6.2
import PackageDescription

let settings: [SwiftSetting] = [
    .defaultIsolation(MainActor.self),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
]

let package = Package(
    name: "OpenCodeCore",
    platforms: [.iOS(.v26)],
    products: [.library(name: "OpenCodeCore", targets: ["OpenCodeCore"])],
    dependencies: [
        .package(url: "https://github.com/pointfreeco/swift-composable-architecture",
                 exact: "1.26.2", traits: ["ComposableArchitecture2Deprecations"]),
        .package(url: "https://github.com/pointfreeco/swift-dependencies", exact: "1.17.1"),
    ],
    targets: [
        .target(name: "OpenCodeCore", dependencies: [
            .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
            .product(name: "Dependencies", package: "swift-dependencies"),
        ], swiftSettings: settings),
        .testTarget(name: "OpenCodeCoreTests", dependencies: ["OpenCodeCore"], swiftSettings: settings),
    ],
    swiftLanguageModes: [.v6]
)
