// swift-tools-version: 6.2
import PackageDescription
let package = Package(name: "Probe", targets: [.target(name: "Core"), .testTarget(name: "CoreTests", dependencies: ["Core"])])
