// swift-tools-version: 6.2
import PackageDescription
let package = Package(
    name: "dep",
    products: [.plugin(name: "DepPlugin", targets: ["DepPlugin"])],
    targets: [
        .executableTarget(name: "DepGen"),
        .plugin(name: "DepPlugin", capability: .buildTool(), dependencies: ["DepGen"]),
    ]
)
