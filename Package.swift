// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KeyboardClean",
    platforms: [
        .macOS("27.0")
    ],
    products: [
        .library(
            name: "KeyboardCleanCore",
            targets: ["KeyboardCleanCore"]
        ),
        .executable(
            name: "KeyboardClean",
            targets: ["KeyboardClean"]
        )
    ],
    targets: [
        .target(
            name: "KeyboardCleanCore",
            path: "Sources/KeyboardCleanCore",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("IOKit")
            ]
        ),
        .executableTarget(
            name: "KeyboardClean",
            dependencies: ["KeyboardCleanCore"],
            path: "Sources/KeyboardClean"
        ),
        .testTarget(
            name: "KeyboardCleanTests",
            dependencies: ["KeyboardCleanCore"],
            path: "Tests/KeyboardCleanTests",
            swiftSettings: [
                .unsafeFlags([
                    "-plugin-path",
                    "/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing"
                ])
            ]
        )
    ]
)
