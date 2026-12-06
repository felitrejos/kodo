// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Kodo",
    platforms: [.macOS(.v26)],
    products: [
        .executable(name: "Kodo", targets: ["Kodo"]),
    ],
    targets: [
        // Pure signal processing and alignment math, kept free of Core Audio so it can be unit tested.
        .target(name: "KodoCore"),
        .executableTarget(
            name: "Kodo",
            dependencies: ["KodoCore"]
        ),
        .testTarget(
            name: "KodoCoreTests",
            dependencies: ["KodoCore"]
        ),
        .testTarget(
            name: "KodoTests",
            dependencies: ["Kodo"]
        ),
    ]
)
