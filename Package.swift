// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "AgentDock",
    products: [
        .library(name: "AgentDockCore", targets: ["AgentDockCore"]),
    ],
    targets: [
        .target(
            name: "AgentDockCore",
            path: "Packages/AgentDockCore/Sources/AgentDockCore"
        ),
        .testTarget(
            name: "AgentDockCoreTests",
            dependencies: ["AgentDockCore"]
        ),
    ]
)
