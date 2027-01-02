@testable import AffectedTestsCore
import Foundation
import Testing

@Suite struct ProjectModelTests {
    @Test func aModelFileHoldsTheToolsOwnModelOrDescribesOutput() throws {
        let described = Project.Model(root: try Project.SwiftPackageReader.unit(describeJSON: SwiftPackageReaderTests.describeData))
        let own = try JSONEncoder().encode(described)
        #expect(try Project.Model(modelFile: own) == described)
        #expect(try Project.Model(modelFile: SwiftPackageReaderTests.describeData) == described)
        #expect(try Project.Model(modelFile: Data(("warning: x\n" + SwiftPackageReaderTests.describeJSON).utf8)) == described)
    }

    @Test func aModelFileWithoutUnitsHasNone() throws {
        let json = #"{"root": "/pkg", "targets": []}"#
        let project = try Project.Model(modelFile: Data(json.utf8))
        #expect(project == Project.Model(root: Project.Unit(directory: "/pkg", targets: [])))
        #expect(project.root.name == "pkg")
        #expect(project.units.isEmpty)
    }

    @Test func aProjectEncodesAndDecodesItsUnits() throws {
        let decoded = try Project.Model(modelFile: try JSONEncoder().encode(Self.project))
        #expect(decoded == Self.project)
        #expect(decoded.root == Project.Unit(directory: "/A", targets: [Self.target("ACore", in: "/A")]))
    }

    @Test func aModelWithoutDynamicLibrariesDecodesAndEncodesThem() throws {
        let json = #"{"root": "/pkg", "targets": [{"name": "Core", "moduleName": "Core", "kind": "library", "directory": "/pkg/Sources/Core", "sources": [], "dependencies": []}]}"#
        let project = try Project.Model(modelFile: Data(json.utf8))
        #expect(project.root.targets.map(\.isInDynamicLibrary) == [false])
        let dynamic = Project.Target(name: "Dyn", moduleName: "Dyn", kind: .library, directory: "/pkg/Sources/Dyn", sources: [], dependencies: [], isInDynamicLibrary: true)
        let encoded = try JSONEncoder().encode(Project.Model(root: Project.Unit(directory: "/pkg", targets: [dynamic])))
        #expect(try Project.Model(modelFile: encoded).root.targets == [dynamic])
    }

    /// The plugin writes the root's products beside its targets, and a
    /// model written before row 98 has none.
    @Test func aModelFileHoldsTheProductsOfEveryUnit() throws {
        let json = #"{"root": "/pkg", "targets": [], "products": [{"name": "Kit", "targets": ["Core"]}], "units": [{"kind": "package", "name": "B", "directory": "/B", "targets": [], "products": [{"name": "BKit", "targets": ["BLib"]}]}]}"#
        let project = try Project.Model(modelFile: Data(json.utf8))
        #expect(project.root.products == [.init(name: "Kit", targets: ["Core"])])
        #expect(project.units.map(\.products) == [[.init(name: "BKit", targets: ["BLib"])]])
        #expect(try Project.Model(modelFile: try JSONEncoder().encode(project)) == project)
        let without = try JSONEncoder().encode(Self.project)
        #expect(!String(decoding: without, as: UTF8.self).contains("products"))
        #expect(try Project.Model(modelFile: without).units.map(\.products) == [[], []])
    }

    @Test func aModelFileMayBeWhatDescribeWrites() throws {
        let json = #"{"name": "Tiny", "path": "/pkg", "targets": [{"name": "Tiny", "type": "library", "path": "Sources/Tiny"}]}"#
        let project = try Project.Model(modelFile: Data(json.utf8))
        #expect(project.root.directory == "/pkg")
        #expect(project.target(named: "Tiny")?.directory == "/pkg/Sources/Tiny")
        #expect(project.units.isEmpty)
    }

    @Test(arguments: [
        ("not json", "not JSON", "not JSON"),
        ("{}", #"no "root""#, #"no "path""#),
        (#"{"root": "/pkg", "targets": [{}]}"#, #"no "name" at targets[0]"#, #"no "path""#),
        (#"{"root": "/A", "targets": [], "units": [{}]}"#, #"no "kind" at units[0]"#, #"no "path""#),
    ])
    func aModelFileOfNeitherKindSaysWhatEachFormatFoundWrong(text: String, asModel: String, asDescribe: String) {
        #expect(throws: Project.ModelFileError(asModel: asModel, asDescribe: asDescribe)) {
            try Project.Model(modelFile: Data(text.utf8))
        }
    }

    /// The decoder's own words differ between Foundation's on Linux and on
    /// macOS, so only the place they are about is checked.
    @Test(arguments: [
        (#"{"root": 1, "path": 1}"#, "root: ", "path: "),
        (#"{"root": null, "path": null}"#, "root: ", "path: "),
        (#"{"root": "/pkg", "targets": [{"name": "A", "moduleName": "A", "kind": "weird", "directory": "/pkg", "sources": [], "dependencies": []}]}"#, "targets[0].kind: ", #"no "path""#),
    ])
    func aWrongValueIsNamedByItsPlace(text: String, asModel: String, asDescribe: String) {
        let error = #expect(throws: Project.ModelFileError.self) {
            try Project.Model(modelFile: Data(text.utf8))
        }
        #expect(error?.asModel.hasPrefix(asModel) == true, "\(error?.asModel ?? "")")
        #expect(error?.asDescribe.hasPrefix(asDescribe) == true, "\(error?.asDescribe ?? "")")
    }

    @Test func aFileThatIsNoObjectGetsTheDecodersWordsAlone() {
        let error = #expect(throws: Project.ModelFileError.self) {
            try Project.Model(modelFile: Data("[]".utf8))
        }
        #expect(error?.asModel.isEmpty == false)
        #expect(error?.asModel.contains(":") == false, "\(error?.asModel ?? "")")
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
        let vendor = Project.Unit(name: "Vendor", directory: "/A/Vendor", targets: [])
        let project = Project.Model(root: Self.project.root, units: Self.project.units + [vendor])
        #expect(project.unit(containing: file)?.name == unit)
    }

    @Test func aProjectWithoutAmbiguitiesOrSharedTargetNamesHasNone() {
        #expect(Self.project.allAmbiguities.isEmpty)
    }

    /// Module aliases let two packages have a target of the same name.
    @Test func aTargetNameInTwoUnitsIsAnAmbiguityAfterTheReaders() {
        let other = Project.Unit(name: "C", directory: "/C", targets: [Self.target("BLib", in: "/C")])
        let project = Project.Model(root: Self.project.root, units: Self.project.units + [other], ambiguities: [Self.ambiguity])
        let reason = "the target name BLib is in more than one unit (../B, ../C), so which one a dependency names is unknown"
        #expect(project.allAmbiguities == [Self.ambiguity, Project.Ambiguity(target: "BLib", candidates: ["BLib"], reason: reason)])
    }

    /// The plugin, which writes the file, knows each product's package.
    @Test func aModelFileHoldsNoAmbiguities() throws {
        let project = Project.Model(root: Self.project.root, units: Self.project.units, ambiguities: [Self.ambiguity])
        let decoded = try Project.Model(modelFile: try JSONEncoder().encode(project))
        #expect(decoded.ambiguities.isEmpty)
        #expect(decoded == Self.project)
    }

    @Test func normalizedStandardizesEveryUnitsPaths() {
        let unit = Project.Unit(name: "B", directory: "/A/../B/", targets: [Self.target("BLib", in: "/A/../B")])
        let project = Project.Model(root: Project.Unit(name: "A", directory: "/A/./", targets: []), units: [unit], ambiguities: [Self.ambiguity]).normalized()
        #expect(project.root.directory == "/A")
        #expect(project.ambiguities == [Self.ambiguity])
        #expect(project.units[0].directory == "/B")
        #expect(project.units[0].targets[0].directory == "/B/Sources/BLib")
    }

    static func target(_ name: String, in directory: String) -> Project.Target {
        .init(
            name: name,
            moduleName: name,
            kind: .library,
            directory: "\(directory)/Sources/\(name)",
            sources: ["\(directory)/Sources/\(name)/\(name).swift"],
            dependencies: []
        )
    }

    static let ambiguity = Project.Ambiguity(target: "ACore", candidates: ["BLib", "DLib"], reason: "first")

    /// A, which depends on B, and on D inside its own folder.
    static let project = Project.Model(
        root: Project.Unit(name: "A", directory: "/A", targets: [Self.target("ACore", in: "/A")]),
        units: [
            Project.Unit(name: "B", directory: "/B", targets: [Self.target("BLib", in: "/B")]),
            Project.Unit(name: "D", directory: "/A/Vendor/D", targets: [Self.target("DLib", in: "/A/Vendor/D")]),
        ]
    )
}
