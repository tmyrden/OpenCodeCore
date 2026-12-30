// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Independent",
    platforms: [.iOS(.v26)],
    products: [.library(name: "Independent", type: .dynamic, targets: ["Independent"])],
    dependencies: [.package(path: "../OpenCodeCore")],
    targets: [.target(name: "Independent", dependencies: ["OpenCodeCore"])]
)
