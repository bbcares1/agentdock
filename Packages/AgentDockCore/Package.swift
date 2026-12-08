// swift-tools-version:5.9
import PackageDescription

// Xcode links this package. It lives in a subfolder so it does not collide with
// the AgentDock.xcodeproj that sits next to the root Package.swift.
let package = Package(
    name: "AgentDockCore",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "AgentDockCore", targets: ["AgentDockCore"]),
    ],
    targets: [
        .target(name: "AgentDockCore"),
    ]
)
