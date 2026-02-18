// swift-tools-version: 5.9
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
    targets: [
        .executableTarget(
            name: "Puhe",
            path: "Sources/Puhe",
            resources: [
                .process("Assets.xcassets")
            ]
        )
    ]
)
