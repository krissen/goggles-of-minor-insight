// swift-tools-version: 5.9
import PackageDescription

// The recognition and assessment logic, free of UIKit so it runs under `swift test` on a Mac.
let package = Package(
    name: "GogglesCore",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [.library(name: "GogglesCore", targets: ["GogglesCore"])],
    targets: [
        .target(name: "GogglesCore", resources: [.process("Resources")]),
        .testTarget(name: "GogglesCoreTests", dependencies: ["GogglesCore"], resources: [.process("Fixtures")]),
    ]
)
