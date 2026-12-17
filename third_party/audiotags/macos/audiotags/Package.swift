// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "audiotags",
    platforms: [.macOS(.v10_15)],
    products: [.library(name: "audiotags", targets: ["audiotags"])],
    targets: [
        .target(name: "audiotags", dependencies: ["AudiotagsLinker"]),
        .target(name: "AudiotagsLinker", dependencies: ["AudiotagsNative"]),
        .binaryTarget(name: "AudiotagsNative", path: "Frameworks/audiotags.xcframework"),
    ]
)
