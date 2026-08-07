// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "WallpaperEngineKit",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "WallpaperEngineKit", targets: ["WallpaperEngineKit"])
    ],
    targets: [
        .target(name: "WallpaperEngineKit", path: "Sources/WallpaperEngineKit"),
        .testTarget(
            name: "WallpaperEngineKitTests",
            dependencies: ["WallpaperEngineKit"],
            path: "Tests/WallpaperEngineKitTests"
        )
    ]
)
