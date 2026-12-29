// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "RadioDependency",
    platforms: [.macOS(.v26)],
    products: [.library(name: "RadioDependency", targets: ["RadioDependency"])],
    dependencies: [
        .package(url: "https://github.com/K3TZR/xLib6000.git", branch: "modern")
    ],
    targets: [
        .target(name: "RadioDependency", dependencies: [
            .product(name: "xLib6000", package: "xLib6000")
        ])
    ]
)
