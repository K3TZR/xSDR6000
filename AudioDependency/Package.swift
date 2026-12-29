// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "AudioDependency",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "AudioDependency", targets: ["AudioDependency"])
    ],
    dependencies: [
        .package(url: "https://github.com/K3TZR/AudioPackage.git", from: "1.0.0")
    ],
    targets: [
        .target(
            name: "AudioDependency",
            dependencies: [.product(name: "AudioPackage", package: "AudioPackage")]
        )
    ]
)
