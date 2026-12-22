// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Puhe",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(
            name: "Puhe",
            targets: ["Puhe"]
        )
    ],
    dependencies: [
        // Pinned: FluidAudio releases often. No traits = speech recognition only (no TTS, diarization or text processing).
        .package(url: "https://github.com/FluidInference/FluidAudio.git", exact: "0.18.7", traits: []),
        .package(url: "https://github.com/sparkle-project/Sparkle.git", exact: "2.11.0")
    ],
    targets: [
        .executableTarget(
            name: "Puhe",
            dependencies: [
                .product(name: "FluidAudio", package: "FluidAudio"),
                .product(name: "Sparkle", package: "Sparkle")
            ],
            path: "Sources/Puhe",
            // build.sh compiles the asset catalog with actool
            exclude: ["Assets.xcassets"],
            // build.sh copies Sparkle.framework into Contents/Frameworks
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
        .testTarget(
            name: "PuheTests",
            dependencies: ["Puhe"],
            path: "Tests/PuheTests"
        )
    ],
    swiftLanguageModes: [.v5]
)
