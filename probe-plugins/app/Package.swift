// swift-tools-version: 6.2
import PackageDescription
let package = Package(
    name: "App",
    dependencies: [.package(path: "../dep"), .package(path: "../..")],
    targets: [
        .executableTarget(name: "Gen"),
        .plugin(name: "GenPlugin", capability: .buildTool(), dependencies: ["Gen"]),
        .plugin(name: "Dumper", capability: .command(intent: .custom(verb: "dumper", description: "d"))),
        .plugin(name: "Lister", capability: .command(intent: .custom(verb: "lister", description: "l"))),
        .target(name: "Core", plugins: ["GenPlugin"]),
        .target(name: "Other", plugins: [.plugin(name: "DepPlugin", package: "dep")]),
        .testTarget(name: "CoreTests", dependencies: ["Core"]),
        .testTarget(name: "OtherTests", dependencies: ["Other"]),
    ]
)
