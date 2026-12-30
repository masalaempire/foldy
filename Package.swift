// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Foldy",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "PaperCore"),
        .executableTarget(name: "Foldy", dependencies: ["PaperCore"]),
        .testTarget(name: "PaperCoreTests", dependencies: ["PaperCore"])
    ]
)
