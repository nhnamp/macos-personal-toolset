// swift-tools-version:6.0
import PackageDescription

// One target per feature. ToolsetCore holds the code that every feature shares.
// ToolsetApp is the menu bar app that hosts all features.
let package = Package(
    name: "MacOSPersonalToolset",
    platforms: [.macOS("26.0")],
    targets: [
        .target(name: "ToolsetCore", path: "Sources/ToolsetCore"),
        .target(name: "HiDPI", dependencies: ["ToolsetCore"], path: "Sources/HiDPI"),
        .target(name: "Mouse", dependencies: ["ToolsetCore"], path: "Sources/Mouse"),
        .target(name: "KeyboardLock", dependencies: ["ToolsetCore"], path: "Sources/KeyboardLock"),
        .target(name: "QuickFolders", dependencies: ["ToolsetCore"], path: "Sources/QuickFolders"),
        .target(name: "QuickMessages", dependencies: ["ToolsetCore"]),
        .testTarget(name: "QuickMessagesTests", dependencies: ["QuickMessages"]),
        .target(name: "WorkspaceMotion", dependencies: ["ToolsetCore"], path: "Sources/WorkspaceMotion"),
        .target(name: "Launchers", dependencies: ["ToolsetCore"]),
        .testTarget(name: "LaunchersTests", dependencies: ["Launchers", "ToolsetCore"]),
        .target(name: "Notes", dependencies: ["ToolsetCore"]),
        .testTarget(name: "NotesTests", dependencies: ["Notes"]),
        .executableTarget(name: "ToolsetApp", dependencies: ["ToolsetCore", "HiDPI", "Mouse", "KeyboardLock", "QuickFolders", "QuickMessages", "Launchers", "WorkspaceMotion", "Notes"], path: "Sources/ToolsetApp"),
        .testTarget(name: "QuickFoldersTests", dependencies: ["QuickFolders", "ToolsetCore"]),
        .testTarget(name: "WorkspaceMotionTests", dependencies: ["WorkspaceMotion"]),
    ],
    swiftLanguageModes: [.v5]
)
