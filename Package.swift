// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "QuadSwift",
    defaultLocalization: "ru",
    platforms: [
        .macOS(.v26),
        .iOS(.v26)
    ],
    products: [
        .library(name: "QuadCore", targets: ["QuadCore"]),
        .executable(name: "Quad", targets: ["QuadMac"])
    ],
    targets: [
        .target(
            name: "QuadCore",
            path: "Sources/QuadCore"
        ),
        .executableTarget(
            name: "QuadMac",
            dependencies: ["QuadCore"],
            path: "Sources/QuadMac"
        ),
        .testTarget(
            name: "QuadCoreTests",
            dependencies: ["QuadCore"],
            path: "Tests/QuadCoreTests"
        )
    ]
)
