// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "MacMenu",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "MacMenu",
            path: "Sources/MacMenu"
        )
    ]
)
