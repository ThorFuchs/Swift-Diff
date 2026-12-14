// swift-tools-version: 6.4
// SPDX-License-Identifier: Apache-2.0
import PackageDescription

let package = Package(
    name: "Swift-Diff",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "SwiftDiff", targets: ["SwiftDiff"]),
    ],
    targets: [
        .target(
            name: "SwiftDiff",
            swiftSettings: [
                .enableUpcomingFeature("ExistentialAny"),
                .enableUpcomingFeature("InternalImportsByDefault"),
            ]
        ),
        .testTarget(
            name: "SwiftDiffTests",
            dependencies: ["SwiftDiff"],
            resources: [.copy("Fixtures")]
        ),
    ],
    swiftLanguageModes: [.v6]
)
