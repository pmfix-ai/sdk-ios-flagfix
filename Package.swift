// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ElokoIOS",
    platforms: [
        .iOS(.v13),
    ],
    products: [
        .library(name: "ElokoIOS", targets: ["ElokoIOS"]),
    ],
    dependencies: [
        .package(url: "https://github.com/pmfix-ai/sdk-swift-flagfix.git", branch: "main"),
    ],
    targets: [
        .target(
            name: "ElokoIOS",
            dependencies: [
                .product(name: "Eloko", package: "Eloko"),
            ]
        ),
    ]
)
