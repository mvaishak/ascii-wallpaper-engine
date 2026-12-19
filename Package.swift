// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AsciifyWallpaper",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "AsciifyWallpaper", path: "App", exclude: ["Assets", "Info.plist"]),
        .testTarget(name: "WallpaperTests", dependencies: ["AsciifyWallpaper"], path: "Tests/Swift")
    ]
)
