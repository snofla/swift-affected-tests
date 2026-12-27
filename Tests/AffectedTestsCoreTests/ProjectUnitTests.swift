@testable import AffectedTestsCore
import Foundation
import Testing

@Suite struct ProjectUnitTests {
    @Test func aUnitIsNamedForItsFolderUnlessNamed() {
        #expect(Project.Unit(directory: "/repo/Packages/Core", targets: []).name == "Core")
        #expect(Project.Unit(name: "CoreKit", directory: "/repo/Packages/Core", targets: []).name == "CoreKit")
    }

    @Test func normalizedStandardizesEveryPath() {
        let target = Project.Target(
            name: "Core",
            moduleName: "Core",
            kind: .library,
            directory: "/pkg/Sources/./Core/",
            sources: ["/pkg/Sources/Other/../Core/Core.swift"],
            dependencies: ["Base"]
        )
        let normalizedTarget = Project.Target(
            name: "Core",
            moduleName: "Core",
            kind: .library,
            directory: "/pkg/Sources/Core",
            sources: ["/pkg/Sources/Core/Core.swift"],
            dependencies: ["Base"]
        )
        let unit = Project.Unit(name: "pkg", directory: "/pkg/", targets: [target])
        let expected = Project.Unit(name: "pkg", directory: "/pkg", targets: [normalizedTarget])
        #expect(unit.normalized() == expected)
    }

    @Test func targetNamedFindsATargetByItsName() {
        let target = Project.Target(name: "Core", moduleName: "Core", kind: .library, directory: "/pkg/Sources/Core", sources: [], dependencies: [])
        let unit = Project.Unit(directory: "/pkg", targets: [target])
        #expect(unit.target(named: "Core") == target)
        #expect(unit.target(named: "Missing") == nil)
    }

    @Test func containsTellsAPathInsideTheFolderFromOneOutside() {
        let unit = Project.Unit(directory: "/repo/tools/affected", targets: [])
        #expect(unit.contains("/repo/tools/affected"))
        #expect(unit.contains("/repo/tools/affected/Sources/Core/Core.swift"))
        #expect(unit.contains("/repo/tools/affected/../affected/README.md"))
        #expect(!unit.contains("/repo/tools/affected-other/README.md"))
        #expect(!unit.contains("/repo/Sources/Core/Core.swift"))
    }

    @Test(arguments: [
        ("/B/Package.swift", true),
        ("/B/Package@swift-6.0.swift", true),
        ("/B/Sub/Package.swift", false),
        ("/B/Sub/Package@swift-6.0.swift", false),
        ("/B/Package.resolved", false),
        ("/C/Package.swift", false),
    ])
    func aPackagesDescriptionIsItsManifest(file: String, isDescription: Bool) {
        #expect(Self.package.isDescription(file) == isDescription)
    }

    @Test(arguments: [
        ("/B/.build/debug/x.o", true),
        ("/B/.swiftpm/config", true),
        ("/B/Sources/.build", false),
        ("/C/.build/x", false),
    ])
    func aPackagesBuildOutputIsInBuildOrSwiftPM(file: String, isBuildOutput: Bool) {
        #expect(Self.package.isBuildOutput(file) == isBuildOutput)
    }

    static let package = Project.Unit(directory: "/B", targets: [ProjectModelTests.target("BLib", in: "/B")])
}
