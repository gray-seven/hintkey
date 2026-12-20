// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Hintkey",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Hintkey", targets: ["Hintkey"]),
        .executable(name: "hintkey-bench", targets: ["hintkey-bench"]),
        // Installed as `hintkey`. A product of that name would overwrite Hintkey on most Mac disks.
        .executable(name: "hintkey-cli", targets: ["hintkey-cli"]),
        .library(name: "HintkeyCore", targets: ["HintkeyCore"]),
    ],
    targets: [
        // Accessibility traversal, labels, key routing. No windows, no views.
        .target(name: "HintkeyCore"),
        // Label values and drawing, straight from the design folder. HintkeyTokens.swift is generated.
        .target(
            name: "HintkeyDesign", path: "design/tokens",
            exclude: ["CONTRAST.txt", "hintkey.tokens.json", "tokens.js"],
            sources: ["HintkeyTokens.swift", "HintLabelPainter.swift"]),
        // Overlay drawing, settings and onboarding. No event taps, no scanning.
        .target(name: "HintkeyUI", dependencies: ["HintkeyCore", "HintkeyDesign"]),
        // Wires the two together: menu bar item, event tap, session state.
        .executableTarget(name: "Hintkey", dependencies: ["HintkeyCore", "HintkeyUI"]),
        // What agents may do, for the command line tool and the MCP server. No windows.
        .target(name: "HintkeyAgent", dependencies: ["HintkeyCore"]),
        .executableTarget(name: "hintkey-cli", dependencies: ["HintkeyAgent"]),
        .executableTarget(name: "hintkey-bench", dependencies: ["HintkeyCore", "HintkeyUI"]),
        .testTarget(name: "HintkeyCoreTests", dependencies: ["HintkeyCore"]),
        .testTarget(name: "HintkeyAgentTests", dependencies: ["HintkeyAgent", "HintkeyCore"]),
        .testTarget(name: "HintkeyUITests", dependencies: ["HintkeyCore", "HintkeyDesign", "HintkeyUI"]),
    ]
)
