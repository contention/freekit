// swift-tools-version: 5.10

import PackageDescription

let package = Package(
    name: "free-setup",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "free-setup", targets: ["free-setup"]),
    ],
    dependencies: [
        .package(url: "https://github.com/tuist/XcodeProj.git", from: "8.27.0"),
    ],
    targets: [
        .executableTarget(
            name: "free-setup",
            dependencies: [
                .product(name: "XcodeProj", package: "XcodeProj"),
            ]
        ),
    ]
)
