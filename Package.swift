// swift-tools-version: 5.9
import PackageDescription

// The recognition and assessment logic, free of UIKit so it runs under `swift test` on a Mac.
let package = Package(
    name: "GogglesCore",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [.library(name: "GogglesCore", targets: ["GogglesCore"])],
    targets: [
        // Optimised in debug builds too, which are what goes on the phone: unoptimised, the war page's pixel loops take
        // over a second a reading there. The flag is allowed because the package is used by its path only.
        .target(name: "GogglesCore", resources: [.process("Resources")], swiftSettings: [.unsafeFlags(["-O"])]),
        .testTarget(name: "GogglesCoreTests", dependencies: ["GogglesCore"], resources: [.process("Fixtures")]),
    ]
)
