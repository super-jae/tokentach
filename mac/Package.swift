// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "TokenTach",
    platforms: [.macOS(.v12)],
    targets: [
        .executableTarget(name: "TokenTach", path: "Sources/TokenTach")
    ]
)
