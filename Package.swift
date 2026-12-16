// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Cobaltype",
    defaultLocalization: "zh-Hans",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "CobaltypeCore",
            targets: ["CobaltypeCore"]
        ),
        .library(
            name: "CobaltypeMCP",
            targets: ["CobaltypeMCP"]
        ),
        .executable(
            name: "CobaltypeApp",
            targets: ["CobaltypeApp"]
        ),
        .executable(
            name: "cobaltype",
            targets: ["CobaltypeCLI"]
        ),
        .executable(
            name: "cobaltype-mcp",
            targets: ["CobaltypeMCPExecutable"]
        )
    ],
    targets: [
        .binaryTarget(
            name: "C2PAC",
            path: "Vendor/C2PA/C2PAC.xcframework"
        ),
        .target(
            name: "CobaltypeCore",
            dependencies: [
                "C2PAC"
            ],
            path: "Sources/CobaltypeCore",
            resources: [.process("Resources")],
            linkerSettings: [
                .linkedLibrary("z"),
                .linkedFramework("ImageIO"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("CoreImage"),
                .linkedFramework("Accelerate"),
                .linkedFramework("Vision"),
                .linkedFramework("UniformTypeIdentifiers")
            ]
        ),
        .target(
            name: "CobaltypeMCP",
            dependencies: ["CobaltypeCore"],
            path: "Sources/CobaltypeMCP"
        ),
        .executableTarget(
            name: "CobaltypeApp",
            dependencies: ["CobaltypeCore"],
            path: "Sources/CobaltypeApp",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("UniformTypeIdentifiers")
            ]
        ),
        .executableTarget(
            name: "CobaltypeCLI",
            dependencies: ["CobaltypeCore", "CobaltypeMCP"],
            path: "Sources/CobaltypeCLI"
        ),
        .executableTarget(
            name: "CobaltypeMCPExecutable",
            dependencies: ["CobaltypeMCP"],
            path: "Sources/CobaltypeMCPExecutable"
        ),
        .testTarget(
            name: "CobaltypeAppTests",
            dependencies: ["CobaltypeApp", "CobaltypeCore"],
            path: "Tests/CobaltypeAppTests"
        ),
        .testTarget(
            name: "CobaltypeCoreTests",
            dependencies: ["CobaltypeCore", "CobaltypeMCP"],
            path: "Tests/CobaltypeCoreTests"
        )
    ]
)
