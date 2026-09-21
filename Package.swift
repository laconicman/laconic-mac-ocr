// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "laconic-mac-ocr",
    platforms: [
        // A host CLI. AVFoundation's async asset loading and Vision's automatic language
        // detection both need macOS 13; which recognition languages exist is checked at run time.
        .macOS(.v13),
    ],
    products: [
        // The CLI you run.
        .executable(name: "laconic-mac-ocr", targets: ["laconic-mac-ocr"]),
        // The testable core: slides out of a video, links out of recognised text.
        .library(name: "LaconicMacOCRCore", targets: ["LaconicMacOCRCore"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.3.0"),
    ],
    targets: [
        .executableTarget(
            name: "laconic-mac-ocr",
            dependencies: [
                "LaconicMacOCRCore",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]
        ),
        .target(name: "LaconicMacOCRCore"),
        .testTarget(
            name: "LaconicMacOCRCoreTests",
            dependencies: ["LaconicMacOCRCore"]
        ),
    ]
)
