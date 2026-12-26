@testable import AffectedTestsCore
import Foundation
import Testing

@Suite struct ProjectModelTests {
    @Test func aModelFileWithoutUnitsHasNone() throws {
        let json = #"{"root": "/pkg", "targets": []}"#
        let project = try Project.Model(modelFile: Data(json.utf8))
        #expect(project == Project.Model(package: PackageModel(root: "/pkg", targets: [])))
        #expect(project.root.name == "pkg")
        #expect(project.units.isEmpty)
    }

    @Test func aProjectEncodesAndDecodesItsUnits() throws {
        let decoded = try Project.Model(modelFile: try JSONEncoder().encode(Self.project))
        #expect(decoded == Self.project)
        #expect(decoded.package == PackageModel(root: "/A", targets: [Self.target("ACore", in: "/A")]))
    }

    @Test func aModelFileMayBeWhatDescribeWrites() throws {
        let json = #"{"name": "Tiny", "path": "/pkg", "targets": [{"name": "Tiny", "type": "library", "path": "Sources/Tiny"}]}"#
        let project = try Project.Model(modelFile: Data(json.utf8))
        #expect(project.root.directory == "/pkg")
        #expect(project.target(named: "Tiny")?.directory == "/pkg/Sources/Tiny")
        #expect(project.units.isEmpty)
    }

    @Test(arguments: [
        ("{}", #"no "root""#, #"no "path""#),
        (#"{"root": "/A", "targets": [], "units": [{}]}"#, #"no "kind" at units[0]"#, #"no "path""#),
    ])
    func aModelFileOfNeitherKindSaysWhatEachFormatFoundWrong(text: String, asModel: String, asDescribe: String) {
        #expect(throws: ModelFileError(asModel: asModel, asDescribe: asDescribe)) {
            try Project.Model(modelFile: Data(text.utf8))
        }
    }

    @Test func theTargetsOfEveryUnitCanBeFound() {
        #expect(Self.project.allTargets.map(\.name) == ["ACore", "BLib", "DLib"])
        #expect(Self.project.target(named: "DLib")?.directory == "/A/Vendor/D/Sources/DLib")
        #expect(Self.project.target(named: "Nothing") == nil)
    }

    @Test(arguments: [
        ("/B/Sources/BLib/B.swift", "B"),
        ("/A/Vendor/D/README.md", "D"),
        ("/A/Sources/ACore/A.swift", nil),
        ("/Bee/x.swift", nil),
    ] as [(String, String?)])
    func aFileIsInTheDeepestUnitThatHoldsIt(file: String, unit: String?) {
        let project = Project.Model(root: Self.project.root, units: Self.project.units + [Project.Unit(name: "Vendor", directory: "/A/Vendor", targets: [])])
        #expect(project.unit(containing: file)?.name == unit)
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
        #expect(Self.unitB.isDescription(file) == isDescription)
    }

    @Test(arguments: [
        ("/B/.build/debug/x.o", true),
        ("/B/.swiftpm/config", true),
        ("/B/Sources/.build", false),
        ("/C/.build/x", false),
    ])
    func aPackagesBuildOutputIsInBuildOrSwiftPM(file: String, isBuildOutput: Bool) {
        #expect(Self.unitB.isBuildOutput(file) == isBuildOutput)
    }

    @Test func normalizedStandardizesEveryUnitsPaths() {
        let unit = Project.Unit(name: "B", directory: "/A/../B/", targets: [Self.target("BLib", in: "/A/../B")])
        let project = Project.Model(root: Project.Unit(name: "A", directory: "/A/./", targets: []), units: [unit]).normalized()
        #expect(project.root.directory == "/A")
        #expect(project.units[0].directory == "/B")
        #expect(project.units[0].targets[0].directory == "/B/Sources/BLib")
        #expect(project.units[0].targets[0].sources == ["/B/Sources/BLib/BLib.swift"])
    }

    static func target(_ name: String, in package: String) -> PackageModel.Target {
        .init(
            name: name,
            moduleName: name,
            kind: .library,
            directory: "\(package)/Sources/\(name)",
            sources: ["\(package)/Sources/\(name)/\(name).swift"],
            dependencies: []
        )
    }

    static let unitB = Project.Unit(name: "B", directory: "/B", targets: [Self.target("BLib", in: "/B")])

    /// A, which depends on B, and on D inside its own folder.
    static let project = Project.Model(
        root: Project.Unit(name: "A", directory: "/A", targets: [Self.target("ACore", in: "/A")]),
        units: [Self.unitB, Project.Unit(name: "D", directory: "/A/Vendor/D", targets: [Self.target("DLib", in: "/A/Vendor/D")])]
    )
}
