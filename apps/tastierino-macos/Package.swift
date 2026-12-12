// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Tastierino",
    defaultLocalization: "it",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "TastierinoCore", targets: ["TastierinoCore"]),
        .executable(name: "Tastierino", targets: ["TastierinoApp"]),
        .executable(name: "tastierino-cli", targets: ["TastierinoCLI"])
    ],
    dependencies: [],
    targets: [
        .target(
            name: "TastierinoCore",
            dependencies: [],
            path: "Sources/TastierinoCore",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("CoreServices"),
                .linkedFramework("Network"),
                .linkedFramework("UserNotifications"),
                .linkedFramework("AppKit"),
                .linkedLibrary("sqlite3")
            ]
        ),
        .executableTarget(
            name: "TastierinoApp",
            dependencies: ["TastierinoCore"],
            path: "Sources/TastierinoApp",
            linkerSettings: [
                .linkedFramework("SwiftUI"),
                .linkedFramework("AppKit")
            ]
        ),
        .executableTarget(
            name: "TastierinoCLI",
            dependencies: ["TastierinoCore"],
            path: "Sources/TastierinoCLI"
        ),
        .testTarget(
            name: "TastierinoCoreTests",
            dependencies: ["TastierinoCore"],
            path: "Tests/TastierinoCoreTests"
        )
    ]
)
