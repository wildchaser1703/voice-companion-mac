// swift-tools-version: 6.0

import PackageDescription

let whisperBuild = "vendor/whisper.cpp/build-static-macos"
let nativeLinkerSettings: [LinkerSetting] = [
    .linkedFramework("Accelerate"),
    .linkedFramework("AppKit"),
    .linkedFramework("ApplicationServices"),
    .linkedFramework("AVFoundation"),
    .linkedFramework("Carbon"),
    .linkedFramework("CoreGraphics"),
    .linkedFramework("Metal"),
    .linkedFramework("MetalKit"),
    .linkedFramework("SwiftUI"),
    .unsafeFlags([
        "-L\(whisperBuild)/src",
        "-L\(whisperBuild)/ggml/src",
        "-L\(whisperBuild)/ggml/src/ggml-metal",
        "-L\(whisperBuild)/ggml/src/ggml-blas",
        "-lwhisper",
        "-lggml",
        "-lggml-cpu",
        "-lggml-metal",
        "-lggml-blas",
        "-lggml-base",
        "-lc++",
    ]),
]

let package = Package(
    name: "VoiceCompanion",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "VoiceCompanion", targets: ["VoiceCompanion"]),
        .executable(name: "VoiceCompanionDiagnostics", targets: ["VoiceCompanionDiagnostics"]),
    ],
    targets: [
        .target(
            name: "WhisperBridge",
            path: "Sources/WhisperBridge",
            publicHeadersPath: "include",
            cSettings: [
                .headerSearchPath("../../vendor/whisper.cpp/include"),
                .headerSearchPath("../../vendor/whisper.cpp/ggml/include"),
            ]
        ),
        .executableTarget(
            name: "VoiceCompanion",
            dependencies: ["WhisperBridge"],
            path: "Sources/VoiceCompanion",
            linkerSettings: nativeLinkerSettings
        ),
        .executableTarget(
            name: "VoiceCompanionDiagnostics",
            dependencies: ["WhisperBridge"],
            path: "Sources/VoiceCompanionDiagnostics",
            linkerSettings: nativeLinkerSettings
        ),
    ]
)
