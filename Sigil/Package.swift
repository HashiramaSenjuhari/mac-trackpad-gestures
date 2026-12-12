// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Sigil",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Sigil", targets: ["Sigil"]),
    ],
    targets: [
        // Pure logic (Foundation + Combine only) — unit-tested on CI.
        .target(name: "SigilCore", path: "Sources/SigilCore"),
        // The macOS app (AppKit + SwiftUI).
        .executableTarget(name: "Sigil", dependencies: ["SigilCore"], path: "Sources/Sigil"),
        .testTarget(name: "SigilCoreTests", dependencies: ["SigilCore"], path: "Tests/SigilCoreTests"),
    ]
)
