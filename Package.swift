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
    dependencies: [
        .package(url: "https://github.com/airbnb/lottie-ios.git", from: "4.4.0")
    ],
    targets: [
        .executableTarget(
            name: "Puhe",
            dependencies: [
                .product(name: "Lottie", package: "lottie-ios")
            ],
            path: "Sources/Puhe",
            resources: [
                .process("Assets.xcassets"),
                .process("Resources")
            ]
        )
    ]
)
