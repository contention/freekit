// swift-tools-version: 5.10
// Swift 5 language mode keeps strict-concurrency checks as warnings, not errors.

import PackageDescription

let package = Package(
    name: "FreeKit",
    defaultLocalization: "en",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "FreeKit", targets: ["FreeKit"])
    ],
    targets: [
        .target(
            name: "FreeKit",
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "FreeKitTests",
            dependencies: ["FreeKit"]
        ),
    ]
)
