// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "FocusCore",
    platforms: [
        .iOS(.v17),
        .watchOS(.v10),
        .macOS(.v14),
    ],
    products: [
        .library(
            name: "FocusCore",
            targets: ["FocusCore"]
        ),
    ],
    targets: [
        .target(
            name: "FocusCore"
        ),
        .testTarget(
            name: "FocusCoreTests",
            dependencies: ["FocusCore"]
        ),
    ]
)
