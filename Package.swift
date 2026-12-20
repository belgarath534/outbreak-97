// swift-tools-version:5.9
// Only for testing the game rules (on any computer). The iPhone app is built from project.yml.
import PackageDescription

let package = Package(
    name: "OutbreakCore",
    products: [.library(name: "OutbreakCore", targets: ["OutbreakCore"])],
    targets: [
        .target(name: "OutbreakCore", path: "Outbreak97/Core"),
        .testTarget(name: "OutbreakCoreTests", dependencies: ["OutbreakCore"], path: "Tests/OutbreakCoreTests"),
    ]
)
