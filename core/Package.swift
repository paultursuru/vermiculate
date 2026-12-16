// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Vermiculate",
    platforms: [.macOS(.v13), .iOS(.v16)],
    products: [.library(name: "VermiculateCore", targets: ["VermiculateCore"])],
    targets: [
        .target(name: "VermiculateCore"),
        .executableTarget(name: "vermiculate", dependencies: ["VermiculateCore"]),
        .testTarget(name: "VermiculateCoreTests", dependencies: ["VermiculateCore"]),
    ]
)
