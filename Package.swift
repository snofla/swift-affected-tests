// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "affected-tests",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "affected-tests", targets: ["affected-tests"]),
        .plugin(name: "AffectedTestsPlugin", targets: ["AffectedTestsPlugin"]),
        .library(name: "AffectedTestsCore", targets: ["AffectedTestsCore"]),
        .library(name: "AffectedTestsSyntax", targets: ["AffectedTestsSyntax"]),
        .library(name: "AffectedTestsCLI", targets: ["AffectedTestsCLI"]),
    ],
    traits: [
        // The tool's SyntaxScanner, which builds swift-syntax with the tool.
        // A package that only wants the plugin may turn it off, and pass
        // `--scanner token`. Item 26 of TODOs-Archive.md.
        .trait(
            name: "SyntaxScanner",
            description: "Builds the tool with SyntaxScanner, its default scanner, and swift-syntax with it."
        ),
        .default(enabledTraits: ["SyntaxScanner"]),
    ],
    dependencies: [
        // SwiftParser for SyntaxScanner; 602 is the release for Swift 6.2.
        // Item 25 of TODOs-Archive.md.
        .package(url: "https://github.com/swiftlang/swift-syntax.git", "602.0.0"..<"603.0.0"),
    ],
    targets: [
        .target(name: "AffectedTestsCore"),
        // Its own target, so that a library user who needs only TokenScanner
        // doesn't build swift-syntax.
        .target(
            name: "AffectedTestsSyntax",
            dependencies: [
                "AffectedTestsCore",
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftParser", package: "swift-syntax"),
            ]
        ),
        .target(
            name: "AffectedTestsCLI",
            dependencies: [
                "AffectedTestsCore",
                .target(name: "AffectedTestsSyntax", condition: .when(traits: ["SyntaxScanner"])),
            ]
        ),
        .executableTarget(name: "affected-tests", dependencies: ["AffectedTestsCLI"]),
        .plugin(
            name: "AffectedTestsPlugin",
            capability: .command(
                intent: .custom(
                    verb: "affected-tests",
                    description: "Print a `swift test --filter` for the tests affected by changes since a git base."
                )
            ),
            dependencies: ["affected-tests"]
        ),
        .target(name: "TestSupport", path: "Tests/TestSupport"),
        .testTarget(name: "AffectedTestsCoreTests", dependencies: ["AffectedTestsCore", "TestSupport"]),
        .testTarget(
            name: "AffectedTestsSyntaxTests",
            dependencies: [
                "AffectedTestsSyntax",
                "AffectedTestsCore",
                "TestSupport",
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftParser", package: "swift-syntax"),
            ]
        ),
        .testTarget(name: "AffectedTestsCLITests", dependencies: ["AffectedTestsCLI", "AffectedTestsCore", "TestSupport"]),
    ]
)

// Every target but the plugin builds in the Swift 6 language mode, which the
// tools version turns on with complete concurrency checking, and with the two
// upcoming features of Approachable Concurrency that the language mode
// leaves off. Items 2 and 12 of TODOs-Archive.md.
// - NonisolatedNonsendingByDefault: a nonisolated async function runs on its
//   caller's actor instead of leaving it (SE-0461).
// - InferIsolatedConformances: a conformance of an isolated type is isolated
//   with it (SE-0470).
for target in package.targets where target.type != .plugin {
    target.swiftSettings = [
        .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
        .enableUpcomingFeature("InferIsolatedConformances"),
    ]
}
// Probe of row 72: a change to the manifest.
