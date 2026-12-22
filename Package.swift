// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ArmenianKeyboard",
    platforms: [.macOS(.v13)],
    targets: [
        // Layout and typing rules. No AppKit, so it can be tested on its own.
        .target(name: "KeyboardCore"),
        .testTarget(name: "KeyboardCoreTests", dependencies: ["KeyboardCore"]),
    ]
)
