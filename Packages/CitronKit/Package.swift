// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CitronKit",
    platforms: [
        .macOS(.v15),
        .iOS(.v18),
    ],
    products: [
        .library(name: "IRCKit", targets: ["IRCKit"]),
    ],
    targets: [
        .target(name: "IRCKit"),
        .testTarget(name: "IRCKitTests", dependencies: ["IRCKit"]),
    ]
)
