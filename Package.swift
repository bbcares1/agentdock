// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AgentDock",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "AgentDock", targets: ["AgentDock"]),
        .library(name: "AgentDockCore", targets: ["AgentDockCore"])
    ],
    dependencies: [
        // SwiftTerm 1.19+ requires swift-tools-version 6.x (Xcode 16+/26), so we cap
        // the range at the last 5.9-compatible releases to keep Xcode 15 working.
        // 1.10.0 is the floor because we use the public `terminate()` API.
        .package(url: "https://github.com/migueldeicaza/SwiftTerm.git", "1.10.0"..<"1.19.0")
    ],
    targets: [
        // Pure status-detection logic. No AppKit, no SwiftTerm: unit-testable anywhere.
        .target(
            name: "AgentDockCore",
            path: "Sources/AgentDockCore"
        ),
        .executableTarget(
            name: "AgentDock",
            dependencies: [
                "AgentDockCore",
                .product(name: "SwiftTerm", package: "SwiftTerm")
            ],
            path: "Sources/AgentDock",
            // App icon and menu bar template PNGs in AgentDock_AgentDock.bundle;
            // Scripts/make-app.sh already copies every *.bundle into the app.
            resources: [
                .process("Resources")
            ]
        ),
        .testTarget(
            name: "AgentDockCoreTests",
            dependencies: ["AgentDockCore"],
            path: "Tests/AgentDockCoreTests"
        ),
        .testTarget(
            name: "AgentDockTests",
            dependencies: ["AgentDock"]
        )
    ]
)
