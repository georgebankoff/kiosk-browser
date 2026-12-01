// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Tab",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "Tab", targets: ["KioskBrowser"])],
    targets: [
        .target(name: "KioskCore"),
        .executableTarget(name: "KioskBrowser", dependencies: ["KioskCore"]),
        .testTarget(name: "KioskCoreTests", dependencies: ["KioskCore"])
    ]
)
