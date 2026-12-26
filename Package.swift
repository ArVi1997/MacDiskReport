// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MacDiskReport",
    defaultLocalization: "fr",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "MacDiskReport", targets: ["MacDiskReport"])
    ],
    targets: [
        .executableTarget(
            name: "MacDiskReport",
            path: "Sources/MacDiskReport"
        )
    ]
)
