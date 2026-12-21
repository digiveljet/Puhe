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
        .package(url: "https://github.com/FluidInference/FluidAudio.git", exact: "0.18.7", traits: [])
    ],
    targets: [
        .executableTarget(
            name: "Puhe",
            dependencies: [
                .product(name: "FluidAudio", package: "FluidAudio")
            ],
            path: "Sources/Puhe",
            // build.sh compiles the asset catalog with actool
            exclude: ["Assets.xcassets"]
        ),
        .testTarget(
            name: "PuheTests",
            dependencies: ["Puhe"],
            path: "Tests/PuheTests"
        )
    ],
    swiftLanguageModes: [.v5]
)
