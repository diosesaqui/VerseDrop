// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "VerseDropCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "VerseDropCore", targets: ["VerseDropCore"]),
    ],
    targets: [
        .target(
            name: "VerseDropCore",
            resources: [
                .copy("Resources/kjv.json"),
                .copy("Resources/daily.json"),
            ]
        ),
        .testTarget(
            name: "VerseDropCoreTests",
            dependencies: ["VerseDropCore"]
        ),
    ]
)
