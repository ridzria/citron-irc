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
        .library(name: "SessionKit", targets: ["SessionKit"]),
        .library(name: "LogKit", targets: ["LogKit"]),
    ],
    targets: [
        .target(name: "IRCKit"),
        .target(name: "SessionKit", dependencies: ["IRCKit"]),
        .target(name: "LogKit", linkerSettings: [.linkedLibrary("sqlite3")]),
        .testTarget(name: "IRCKitTests", dependencies: ["IRCKit"]),
        .testTarget(name: "SessionKitTests", dependencies: ["SessionKit", "IRCKit"]),
        .testTarget(name: "LogKitTests", dependencies: ["LogKit"]),
    ]
)
