// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "BestDisplay",
    defaultLocalization: "de",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .library(name: "BestDisplayCore", targets: ["BestDisplayCore"]),
        .executable(name: "BestDisplay", targets: ["BestDisplayApp"]),
        .executable(name: "bestdisplay-cli", targets: ["BestDisplayCLI"])
    ],
    targets: [
        .target(
            name: "CDisplayBridge",
            path: "Sources/CDisplayBridge",
            publicHeadersPath: "include",
            cSettings: [
                .unsafeFlags(["-fobjc-arc"])
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("ColorSync"),
                .linkedFramework("IOKit"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("QuartzCore")
            ]
        ),
        .target(
            name: "BestDisplayCore",
            dependencies: ["CDisplayBridge"],
            path: "Sources/BestDisplayCore",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("CoreImage"),
                .linkedFramework("ColorSync"),
                .linkedFramework("Metal"),
                .linkedFramework("MetalKit"),
                .linkedFramework("ScreenCaptureKit"),
                .linkedFramework("CoreMedia"),
                .linkedFramework("CoreVideo"),
                .linkedFramework("IOKit"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("Carbon"),
                .linkedFramework("Network"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("UserNotifications")
            ]
        ),
        .executableTarget(
            name: "BestDisplayApp",
            dependencies: ["BestDisplayCore", "CDisplayBridge"],
            path: "Sources/BestDisplayApp",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ],
            linkerSettings: [
                .linkedFramework("SwiftUI"),
                .linkedFramework("AppKit")
            ]
        ),
        .executableTarget(
            name: "BestDisplayCLI",
            dependencies: ["BestDisplayCore"],
            path: "Sources/BestDisplayCLI",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .executableTarget(
            name: "BestDisplayTests",
            dependencies: ["BestDisplayCore", "CDisplayBridge"],
            path: "Tests/BestDisplayCoreTests",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
