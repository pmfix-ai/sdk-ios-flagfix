// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "FlagFixIOS",
    platforms: [
        .iOS(.v13),
    ],
    products: [
        .library(name: "FlagFixIOS", targets: ["FlagFixIOS"]),
    ],
    dependencies: [
        .package(url: "https://github.com/pmfix-ai/sdk-swift-flagfix.git", branch: "main"),
    ],
    targets: [
        .target(
            name: "FlagFixIOS",
            dependencies: [
                .product(name: "FlagFix", package: "FlagFix"),
            ]
        ),
    ]
)
