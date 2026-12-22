// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ArmenianKeyboard",
    platforms: [.macOS(.v13), .iOS(.v16)],
    // The iPhone keyboard uses the same typing rules and words.
    products: [.library(name: "KeyboardCore", targets: ["KeyboardCore"])],
    targets: [
        // Layout and typing rules. No AppKit, so it can be tested on its own.
        .target(name: "KeyboardCore"),
        // The InputMethodKit layer that connects the core to macOS.
        .target(name: "InputMethod", dependencies: ["KeyboardCore"]),
        .executableTarget(name: "ArmenianKeyboard", dependencies: ["InputMethod"]),
        // Developer tool that measures autocorrect on real text.
        .executableTarget(name: "AccuracyCheck", dependencies: ["KeyboardCore"]),
        // Developer tool that packs which words follow which.
        .executableTarget(name: "BuildConnections", dependencies: ["KeyboardCore"]),
        .testTarget(name: "KeyboardCoreTests", dependencies: ["KeyboardCore"]),
        .testTarget(name: "InputMethodTests", dependencies: ["InputMethod"]),
    ]
)
