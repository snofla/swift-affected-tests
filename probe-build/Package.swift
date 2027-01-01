// swift-tools-version: 6.2
import Foundation
import PackageDescription

let testTargets: [Target] = [
    .testTarget(name: "FastTests", dependencies: ["Fast"]),
    .testTarget(name: "SlowTests", dependencies: ["Slow"]),
]
// TEST_TARGETS, when set, names the test targets to build, separated by commas.
let selected = ProcessInfo.processInfo.environment["TEST_TARGETS"].map { $0.split(separator: ",").map(String.init) }

let package = Package(name: "Probe", targets: [
    .target(name: "Fast"),
    .target(name: "Slow"),
] + testTargets.filter { target in selected?.contains(target.name) ?? true })
