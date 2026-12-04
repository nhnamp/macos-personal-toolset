// swift-tools-version:6.0
import PackageDescription

// One target per feature. ToolsetCore holds the code that every feature shares.
// ToolsetApp is the menu bar app that hosts all features.
let package = Package(
    name: "MacOSPersonalToolset",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "ToolsetCore", path: "Sources/ToolsetCore"),
        .target(name: "HiDPI", dependencies: ["ToolsetCore"], path: "Sources/HiDPI"),
        .target(name: "WindowSwitcher", dependencies: ["ToolsetCore"], path: "Sources/WindowSwitcher"),
        .target(name: "Mouse", dependencies: ["ToolsetCore"], path: "Sources/Mouse"),
        .target(name: "KeyboardLock", dependencies: ["ToolsetCore"], path: "Sources/KeyboardLock"),
        .target(name: "QuickFolders", dependencies: ["ToolsetCore"], path: "Sources/QuickFolders"),
        .target(name: "SessionMonitor", dependencies: ["ToolsetCore"], path: "Sources/SessionMonitor"),
        .target(name: "WorkspaceMotion", dependencies: ["ToolsetCore"], path: "Sources/WorkspaceMotion"),
        .executableTarget(name: "ToolsetApp", dependencies: ["ToolsetCore", "HiDPI", "WindowSwitcher", "Mouse", "KeyboardLock", "QuickFolders", "SessionMonitor", "WorkspaceMotion"], path: "Sources/ToolsetApp"),
        .testTarget(name: "SessionMonitorTests", dependencies: ["SessionMonitor"]),
        .testTarget(name: "WorkspaceMotionTests", dependencies: ["WorkspaceMotion"]),
    ],
    swiftLanguageModes: [.v5]
)
