// swift-tools-version:6.2
import PackageDescription

// The checker of CONVENTIONS.md's mechanical rules, a package of its own so
// that the tool's package keeps building without swift-syntax. It takes
// swift-syntax at the tool's version. Item 42 of TODOs-Archive.md.
let package = Package(
    name: "conventions",
    platforms: [.macOS(.v13)],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-syntax.git", "602.0.0"..<"603.0.0"),
    ],
    targets: [
        .target(
            name: "ConventionsCore",
            dependencies: [
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftParser", package: "swift-syntax"),
                .product(name: "SwiftOperators", package: "swift-syntax"),
            ]
        ),
        .executableTarget(name: "conventions", dependencies: ["ConventionsCore"]),
        .testTarget(name: "ConventionsCoreTests", dependencies: ["ConventionsCore"]),
    ]
)

// Every target builds in the Swift 6 language mode with the two upcoming
// features of Approachable Concurrency, as the tool's targets do.
for target in package.targets {
    target.swiftSettings = [
        .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
        .enableUpcomingFeature("InferIsolatedConformances"),
    ]
}
