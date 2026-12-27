@testable import AffectedTestsCore
import Foundation
import Testing

/// Selection across the units of a project, here local packages (row 88),
/// in this layout of a repository:
///
///   app/Packages/A    the package: ACore, AOther, APlain, and a test target
///                     for each, which imports it
///   app/Packages/B    BLib (uses BUtil and C's CLib), BOther, BUtil
///   app/Packages/C    CLib
///   A/Vendor/D        DLib, a local package inside A's folder
///
///   ACore uses B's BLib; AOther uses B's BOther and D's DLib.
@Suite struct LocalPackagesTests {
    @Test func aChangeInALocalPackageOfALocalPackageSelectsTheTestsThatImportWhatItAffects() {
        let s = self.select(["/repo/app/Packages/C/Sources/CLib/C.swift"])
        #expect(s.runAllReason == nil)
        #expect(s.changedModules == ["CLib"])
        #expect(s.affectedModules == ["ACore", "BLib", "CLib"])
        #expect(s.testTargets.map(\.target) == ["ACoreTests"])
    }

    /// The Maintainer prefers every test of the ambiguous part to a guess.
    @Test func aChangeThatReachesAnAmbiguityRunsTheTestTargetsThatDependOnItWhole() throws {
        let s = self.select(["/repo/app/Packages/C/Sources/CLib/C.swift"], project: Self.impreciseProject)
        #expect(s.runAllReason == nil)
        let selection = try #require(s.testTargets.first)
        #expect(s.testTargets.map(\.target) == ["ACoreTests"])
        #expect(selection.all)
        #expect(selection.reasons.contains("which BLib ACore uses is unknown; running the whole target"))
    }

    @Test(arguments: [
        ("/repo/app/Packages/B/Sources/BOther/O.swift", "AOtherTests"),
        ("/repo/app/Packages/A/Tests/ACoreTests/ACoreTests.swift", "ACoreTests"),
    ])
    func aChangeThatReachesNoAmbiguityIsSelectedAsAlways(file: String, testTarget: String) throws {
        let imprecise = self.select([file], project: Self.impreciseProject)
        #expect(imprecise == self.select([file]))
        #expect(imprecise.testTargets.map(\.target) == [testTarget])
        #expect(try #require(imprecise.testTargets.first).all == false)
    }

    @Test func aChangeInALocalPackageSelectsOnlyTheTestsOfWhatUsesIt() {
        let s = self.select(["/repo/app/Packages/B/Sources/BOther/O.swift"])
        #expect(s.affectedModules == ["AOther", "BOther"])
        #expect(s.testTargets.map(\.target) == ["AOtherTests"])
    }

    @Test func aLocalPackageInsideThePackagesFolderBelongsToItsOwnTargets() {
        let s = self.select(["/repo/app/Packages/A/Vendor/D/Sources/DLib/D.swift"])
        #expect(s.runAllReason == nil)
        #expect(s.affectedModules == ["AOther", "DLib"])
        #expect(s.testTargets.map(\.target) == ["AOtherTests"])
    }

    @Test(arguments: [
        ("/repo/app/Packages/B/Package.swift", "../B/Package.swift changed"),
        ("/repo/app/Packages/B/Package@swift-6.0.swift", "../B/Package@swift-6.0.swift changed"),
        ("/repo/app/Packages/A/Vendor/D/Package.swift", "Vendor/D/Package.swift changed"),
    ])
    func aLocalPackagesManifestRunsEverything(file: String, reason: String) {
        #expect(self.select([file]).runAllReason == reason)
    }

    @Test func aFileOfALocalPackageThatNoTargetOwnsIsIgnoredEvenInsideThePackagesFolder() {
        let s = self.select([
            "/repo/app/Packages/B/Tests/BTests/BTests.swift",
            "/repo/app/Packages/B/README.md",
            "/repo/app/Packages/A/Vendor/D/README.md",
        ])
        #expect(s.runAllReason == nil)
        #expect(s.ignoredFiles == ["../B/Tests/BTests/BTests.swift", "../B/README.md", "Vendor/D/README.md"])
        #expect(s.testTargets.isEmpty)
    }

    @Test func aFileOfThePackageItselfThatNoTargetOwnsStillRunsEverything() {
        let s = self.select(["/repo/app/Packages/A/README.md"])
        #expect(s.runAllReason == SelectorTests.unowned("README.md"))
    }

    @Test(arguments: ["/repo/app/Packages/B/.build/debug/x.o", "/repo/app/Packages/A/Vendor/D/.swiftpm/x"])
    func aLocalPackagesBuildOutputIsNoChange(file: String) {
        let s = self.select([file])
        #expect(s.runAllReason == nil)
        #expect(s.ignoredFiles.isEmpty)
    }

    @Test func theMapNamesAFileOfALocalPackage() throws {
        let json = #"{"entries": [{"paths": ["../B/README.md"], "testFiles": ["Tests/APlainTests/APlainTests.swift"]}]}"#
        let map = try TestMap(json: Data(json.utf8), unit: Self.project.root, boundary: "/repo")
        let s = self.select(["/repo/app/Packages/B/README.md"], options: .init(testMap: map))
        #expect(s.ignoredFiles.isEmpty)
        #expect(s.testTargets.map(\.target) == ["APlainTests"])
    }

    func select(
        _ changed: [String],
        options: AffectedTestsCore.Selector.Options = .init(),
        project: Project.Model = Self.project
    ) -> Selection {
        let selector = Selector(project: project, options: options) { path in
            Self.files[path].map(TokenScanner.scan)
        }
        return selector.select(changedFiles: changed)
    }

    static func target(
        _ name: String,
        _ kind: Project.Target.Kind = .library,
        in package: String,
        file: String,
        dependencies: [String] = []
    ) -> Project.Target {
        let directory = "\(package)/\(kind == .test ? "Tests" : "Sources")/\(name)"
        return .init(
            name: name,
            moduleName: name,
            kind: kind,
            directory: directory,
            sources: ["\(directory)/\(file)"],
            dependencies: dependencies
        )
    }

    /// The project, where which BLib ACore uses is unknown.
    static let impreciseProject = Project.Model(
        root: Self.project.root,
        units: Self.project.units,
        ambiguities: [Project.Ambiguity(target: "ACore", candidates: ["BLib"], reason: "which BLib ACore uses is unknown")]
    )

    static let a = "/repo/app/Packages/A"
    static let b = "/repo/app/Packages/B"
    static let c = "/repo/app/Packages/C"
    static let d = "/repo/app/Packages/A/Vendor/D"

    static let project = Project.Model(
        root: Project.Unit(name: "A", directory: Self.a, targets: [
            Self.target("ACore", in: Self.a, file: "A.swift", dependencies: ["BLib"]),
            Self.target("AOther", in: Self.a, file: "O.swift", dependencies: ["BOther", "DLib"]),
            Self.target("APlain", in: Self.a, file: "P.swift"),
            Self.target("ACoreTests", .test, in: Self.a, file: "ACoreTests.swift", dependencies: ["ACore"]),
            Self.target("AOtherTests", .test, in: Self.a, file: "AOtherTests.swift", dependencies: ["AOther"]),
            Self.target("APlainTests", .test, in: Self.a, file: "APlainTests.swift", dependencies: ["APlain"]),
        ]),
        units: [
            .init(
                name: "B",
                directory: Self.b,
                targets: [
                    Self.target("BLib", in: Self.b, file: "B.swift", dependencies: ["BUtil", "CLib"]),
                    Self.target("BOther", in: Self.b, file: "O.swift"),
                    Self.target("BUtil", in: Self.b, file: "U.swift"),
                ]
            ),
            .init(name: "D", directory: Self.d, targets: [Self.target("DLib", in: Self.d, file: "D.swift")]),
            .init(name: "C", directory: Self.c, targets: [Self.target("CLib", in: Self.c, file: "C.swift")]),
        ]
    )

    static let files: [String: String] = [
        "\(Self.a)/Tests/ACoreTests/ACoreTests.swift": "import Testing\nimport ACore\n@Test func aIsSix() {}\n",
        "\(Self.a)/Tests/AOtherTests/AOtherTests.swift": "import Testing\nimport AOther\n@Test func aoIsNine() {}\n",
        "\(Self.a)/Tests/APlainTests/APlainTests.swift": "import Testing\nimport APlain\n@Test func pIsSeven() {}\n",
    ]
}
