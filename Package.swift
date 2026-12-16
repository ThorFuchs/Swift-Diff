// swift-tools-version: 6.4
// SPDX-License-Identifier: Apache-2.0
import PackageDescription

let package = Package(
    name: "Swift-Diff",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "SwiftDiff", targets: ["SwiftDiff"]),
        .library(name: "SwiftDiffHighlight", targets: ["SwiftDiffHighlight"]),
        .library(name: "SwiftDiffEditor", targets: ["SwiftDiffEditor"]),
        .executable(name: "swift-diff", targets: ["SwiftDiffTool"]),
    ],
    dependencies: [
        .package(url: "https://github.com/ThorFuchs/Swift-Highlight.git", from: "1.8.0"),
    ],
    targets: [
        .target(
            name: "SwiftDiff",
            swiftSettings: [
                .enableUpcomingFeature("ExistentialAny"),
                .enableUpcomingFeature("InternalImportsByDefault"),
            ]
        ),
        .target(
            name: "SwiftDiffHighlight",
            dependencies: [
                "SwiftDiff",
                .product(name: "SwiftHighlight", package: "Swift-Highlight"),
                .product(name: "SwiftHighlightHTML", package: "Swift-Highlight"),
            ],
            swiftSettings: [
                .enableUpcomingFeature("ExistentialAny"),
                .enableUpcomingFeature("InternalImportsByDefault"),
            ]
        ),
        .target(
            name: "SwiftDiffEditor",
            dependencies: [
                "SwiftDiff",
                "SwiftDiffHighlight",
                .product(name: "SwiftHighlight", package: "Swift-Highlight"),
                .product(name: "SwiftHighlightApple", package: "Swift-Highlight"),
                .product(name: "SwiftHighlightEditor", package: "Swift-Highlight"),
            ],
            swiftSettings: [
                .enableUpcomingFeature("ExistentialAny"),
                .enableUpcomingFeature("InternalImportsByDefault"),
            ]
        ),
        .executableTarget(
            name: "SwiftDiffTool",
            dependencies: [
                "SwiftDiff",
                "SwiftDiffHighlight",
                .product(name: "SwiftHighlight", package: "Swift-Highlight"),
            ],
            swiftSettings: [
                .enableUpcomingFeature("ExistentialAny"),
                .enableUpcomingFeature("InternalImportsByDefault"),
            ]
        ),
        .testTarget(
            name: "SwiftDiffHighlightTests",
            dependencies: [
                "SwiftDiff",
                "SwiftDiffHighlight",
                .product(name: "SwiftHighlight", package: "Swift-Highlight"),
            ]
        ),
        .testTarget(
            name: "SwiftDiffEditorTests",
            dependencies: [
                "SwiftDiff",
                "SwiftDiffHighlight",
                "SwiftDiffEditor",
                .product(name: "SwiftHighlight", package: "Swift-Highlight"),
                .product(name: "SwiftHighlightApple", package: "Swift-Highlight"),
                .product(name: "SwiftHighlightEditor", package: "Swift-Highlight"),
            ]
        ),
        .testTarget(
            name: "SwiftDiffTests",
            dependencies: ["SwiftDiff"],
            resources: [.copy("Fixtures"), .copy("MergeFixtures"), .copy("WhitespaceFixtures")]
        ),
    ],
    swiftLanguageModes: [.v6]
)
