// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "PairGUI",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "PairGUI",
            path: "Sources/PairGUI"
        )
    ]
)
