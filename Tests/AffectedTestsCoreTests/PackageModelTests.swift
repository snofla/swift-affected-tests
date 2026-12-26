@testable import AffectedTestsCore
import Foundation
import TestSupport
import Testing

@Suite struct PackageModelTests {
    @Test func describeJSONMakesPathsAbsoluteAndKeepsDependencies() throws {
        let model = try PackageModel(describeJSON: Self.describeData)
        #expect(model.root == "/pkg")
        let library = try #require(model.target(named: "my-lib"))
        let expected = PackageModel.Target(
            name: "my-lib",
            moduleName: "my_lib",
            kind: .library,
            directory: "/pkg/Sources/my-lib",
            sources: ["/pkg/Sources/my-lib/A.swift", "/pkg/Sources/my-lib/Sub/B.swift"],
            dependencies: ["Core-Kit"]
        )
        #expect(library == expected)
    }

    @Test func aModelFileHoldsTheToolsOwnModelOrDescribesOutput() throws {
        let described = try PackageModel(describeJSON: Self.describeData)
        let own = try JSONEncoder().encode(described)
        #expect(try PackageModel(modelFile: own) == described)
        #expect(try PackageModel(modelFile: Self.describeData) == described)
        #expect(try PackageModel(modelFile: Data(("warning: x\n" + Self.describeJSON).utf8)) == described)
    }

    @Test(arguments: [
        ("not json", "not JSON", "not JSON"),
        ("{}", #"no "root""#, #"no "path""#),
        (#"{"root": "/pkg", "targets": [{}]}"#, #"no "name" at targets[0]"#, #"no "path""#),
    ])
    func aModelFileOfNeitherKindSaysWhatEachFormatFoundWrong(text: String, asModel: String, asDescribe: String) {
        #expect(throws: ModelFileError(asModel: asModel, asDescribe: asDescribe)) {
            try PackageModel(modelFile: Data(text.utf8))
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
        let error = #expect(throws: ModelFileError.self) {
            try PackageModel(modelFile: Data(text.utf8))
        }
        #expect(error?.asModel.hasPrefix(asModel) == true, "\(error?.asModel ?? "")")
        #expect(error?.asDescribe.hasPrefix(asDescribe) == true, "\(error?.asDescribe ?? "")")
    }

    @Test func aFileThatIsNoObjectGetsTheDecodersWordsAlone() {
        let error = #expect(throws: ModelFileError.self) {
            try PackageModel(modelFile: Data("[]".utf8))
        }
        #expect(error?.asModel.isEmpty == false)
        #expect(error?.asModel.contains(":") == false, "\(error?.asModel ?? "")")
    }

    @Test func describeJSONDerivesAMissingModuleName() throws {
        let model = try PackageModel(describeJSON: Self.describeData)
        let core = try #require(model.target(named: "Core-Kit"))
        #expect(core.moduleName == "Core_Kit")
        #expect(core.dependencies.isEmpty)
    }

    @Test func describeJSONMapsTargetTypesToKinds() throws {
        let model = try PackageModel(describeJSON: Self.describeData)
        let kinds = model.targets.map(\.kind)
        #expect(kinds == [.library, .library, .test, .executable, .macro, .plugin, .snippet, .other])
    }

    @Test func describeJSONMarksTheTargetsOfADynamicLibrary() throws {
        let json = """
            {"name": "P", "path": "/pkg",
             "targets": [
               {"name": "DynKit", "type": "library", "path": "Sources/DynKit"},
               {"name": "StaticKit", "type": "library", "path": "Sources/StaticKit"},
               {"name": "Core", "type": "library", "path": "Sources/Core"},
               {"name": "tool", "type": "executable", "path": "Sources/tool"}
             ],
             "products": [
               {"name": "Dyn", "type": {"library": ["dynamic"]}, "targets": ["DynKit"]},
               {"name": "Static", "type": {"library": ["static"]}, "targets": ["StaticKit"]},
               {"name": "Auto", "type": {"library": ["automatic"]}, "targets": ["Core"]},
               {"name": "tool", "type": {"executable": null}, "targets": ["tool"]}
             ]}
            """
        let model = try PackageModel(describeJSON: Data(json.utf8))
        #expect(model.targets.map(\.isInDynamicLibrary) == [true, false, false, false])
        #expect(model.targets.map(\.runsOnItsOwn) == [true, false, false, true])
        let withoutProducts = try PackageModel(describeJSON: Self.describeData)
        #expect(withoutProducts.targets.map(\.isInDynamicLibrary) == Array(repeating: false, count: 8))
    }

    @Test func aModelWithoutDynamicLibrariesDecodesAndEncodesThem() throws {
        let json = #"{"root": "/pkg", "targets": [{"name": "Core", "moduleName": "Core", "kind": "library", "directory": "/pkg/Sources/Core", "sources": [], "dependencies": []}]}"#
        let model = try JSONDecoder().decode(PackageModel.self, from: Data(json.utf8))
        #expect(model.targets.map(\.isInDynamicLibrary) == [false])
        let dynamic = PackageModel.Target(name: "Dyn", moduleName: "Dyn", kind: .library, directory: "/pkg/Sources/Dyn", sources: [], dependencies: [], isInDynamicLibrary: true)
        let encoded = try JSONEncoder().encode(PackageModel(root: "/pkg", targets: [dynamic]))
        let decoded = try JSONDecoder().decode(PackageModel.self, from: encoded)
        #expect(decoded.targets == [dynamic])
    }

    @Test func describeJSONThrowsOnTextThatIsNotJSON() {
        #expect(throws: (any Error).self) {
            try PackageModel(describeJSON: Data("warning: x\n{}".utf8))
        }
    }

    @Test func normalizedStandardizesEveryPath() {
        let target = PackageModel.Target(
            name: "Core",
            moduleName: "Core",
            kind: .library,
            directory: "/pkg/Sources/./Core/",
            sources: ["/pkg/Sources/Other/../Core/Core.swift"],
            dependencies: ["Base"]
        )
        let normalizedTarget = PackageModel.Target(
            name: "Core",
            moduleName: "Core",
            kind: .library,
            directory: "/pkg/Sources/Core",
            sources: ["/pkg/Sources/Core/Core.swift"],
            dependencies: ["Base"]
        )
        let model = PackageModel(root: "/pkg/", targets: [target])
        let expected = PackageModel(root: "/pkg", targets: [normalizedTarget])
        #expect(model.normalized() == expected)
    }

    @Test func targetNamedFindsATargetByItsName() {
        let target = PackageModel.Target(name: "Core", moduleName: "Core", kind: .library, directory: "/pkg/Sources/Core", sources: [], dependencies: [])
        let model = PackageModel(root: "/pkg", targets: [target])
        #expect(model.target(named: "Core") == target)
        #expect(model.target(named: "Missing") == nil)
    }

    @Test func containsTellsAPathInsideTheRootFromOneOutside() {
        let model = PackageModel(root: "/repo/tools/affected", targets: [])
        #expect(model.contains("/repo/tools/affected"))
        #expect(model.contains("/repo/tools/affected/Sources/Core/Core.swift"))
        #expect(model.contains("/repo/tools/affected/../affected/README.md"))
        #expect(!model.contains("/repo/tools/affected-other/README.md"))
        #expect(!model.contains("/repo/Sources/Core/Core.swift"))
    }

    @Test func describeReadsAPackageWithSwiftPM() throws {
        let directory = try TemporaryDirectory()
        defer {
            directory.remove()
        }
        try directory.write(Self.manifest, to: "Package.swift")
        let source = try directory.write("public let tiny = 1\n", to: "Sources/Tiny/Tiny.swift")
        let model = try PackageModel.describe(packageAt: directory.path)
        let tiny = try #require(model.target(named: "Tiny"))
        #expect(model.root == directory.path)
        #expect(tiny.kind == .library)
        #expect(tiny.sources == [source])
    }

    @Test(arguments: [
        ("warning: old toolchain\n{\"name\": \"A\"}\n", "{\"name\": \"A\"}\n"),
        ("{}", "{}"),
        ("no JSON here", "no JSON here"),
    ])
    func jsonInDescribeOutputStartsAtTheFirstBrace(output: String, expected: String) {
        let json = PackageModel.json(inDescribeOutput: output)
        #expect(String(decoding: json, as: UTF8.self) == expected)
    }

    @Test func describeThrowsOutsideAPackage() throws {
        let directory = try TemporaryDirectory()
        defer {
            directory.remove()
        }
        #expect(throws: ShellError.self) {
            try PackageModel.describe(packageAt: directory.path)
        }
    }

    @Test func describeFollowsLocalPackagesEachOnceAndResolvesTheirProducts() throws {
        var described = [String]()
        let model = try PackageModel.describe(packageAt: "/repo/A") { directory in
            described.append(directory)
            return Data(try #require(Self.localDescribes[directory]).utf8)
        }
        #expect(described == ["/repo/A", "/repo/B", "/repo/A/Vendor/D", "/repo/E", "/repo/C"])
        #expect(model.root == "/repo/A")
        #expect(model.localPackages.map(\.name) == ["B", "D", "E", "C"])
        #expect(model.localPackages.map(\.directory) == ["/repo/B", "/repo/A/Vendor/D", "/repo/E", "/repo/C"])
        #expect(model.target(named: "ETool")?.kind == .executable)
        #expect(model.target(named: "ACore")?.dependencies == ["APlain", "BLib", "DLib"])
        #expect(model.target(named: "BLib")?.dependencies == ["CLib"])
        #expect(model.target(named: "BLib")?.directory == "/repo/B/Sources/BLib")
        #expect(model.target(named: "BLib")?.isInDynamicLibrary == true)
        // A local package's test targets are left out, and a product of a
        // package fetched from a URL names no target.
        #expect(model.target(named: "BTests") == nil)
        #expect(model.target(named: "DLib")?.dependencies == [])
    }

    @Test func aModelFileWithoutLocalPackagesHasNone() throws {
        let json = #"{"root": "/pkg", "targets": []}"#
        let model = try PackageModel(modelFile: Data(json.utf8))
        #expect(model.localPackages.isEmpty)
    }

    @Test func aModelWithLocalPackagesEncodesAndDecodesThem() throws {
        let local = PackageModel.LocalPackage(name: "B", directory: "/B", targets: [Self.target("BLib", in: "/B")])
        let model = PackageModel(root: "/A", targets: [Self.target("ACore", in: "/A")], localPackages: [local])
        let decoded = try PackageModel(modelFile: try JSONEncoder().encode(model))
        #expect(decoded == model)
        #expect(decoded.allTargets.map(\.name) == ["ACore", "BLib"])
        #expect(decoded.target(named: "BLib") == local.targets[0])
    }

    @Test func normalizedStandardizesTheLocalPackagesPaths() {
        let local = PackageModel.LocalPackage(name: "B", directory: "/A/../B/", targets: [Self.target("BLib", in: "/A/../B")])
        let model = PackageModel(root: "/A", targets: [], localPackages: [local]).normalized()
        #expect(model.localPackages[0].directory == "/B")
        #expect(model.localPackages[0].targets[0].directory == "/B/Sources/BLib")
        #expect(model.localPackages[0].targets[0].sources == ["/B/Sources/BLib/BLib.swift"])
    }

    @Test func describeReadsALocalPackageWithSwiftPM() throws {
        let directory = try TemporaryDirectory()
        defer {
            directory.remove()
        }
        try directory.write(Self.dependingManifest, to: "A/Package.swift")
        try directory.write("import BLib\n", to: "A/Sources/ACore/A.swift")
        try directory.write(Self.localManifest, to: "B/Package.swift")
        let source = try directory.write("public let b = 1\n", to: "B/Sources/BLib/B.swift")
        let model = try PackageModel.describe(packageAt: directory.path + "/A")
        #expect(model.localPackages.map(\.directory) == [directory.path + "/B"])
        #expect(model.target(named: "ACore")?.dependencies == ["BLib"])
        #expect(model.target(named: "BLib")?.sources == [source])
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

    /// What `swift package describe` gives in each folder: A depends on B and
    /// on D, inside its own folder, and on E, which has no products, by path;
    /// B and D depend on C, and D on a package fetched from a URL.
    static let localDescribes: [String: String] = [
        "/repo/A": """
            {"name": "A", "path": "/repo/A",
             "dependencies": [{"identity": "b", "type": "fileSystem", "path": "/repo/B"},
                              {"identity": "d", "type": "fileSystem", "path": "/repo/A/Vendor/./D"},
                              {"identity": "e", "type": "fileSystem", "path": "/repo/E"}],
             "targets": [
               {"name": "ACore", "type": "library", "path": "Sources/ACore", "sources": ["A.swift"],
                "target_dependencies": ["APlain"], "product_dependencies": ["BLib", "DLib"]},
               {"name": "APlain", "type": "library", "path": "Sources/APlain", "sources": ["P.swift"]}]}
            """,
        "/repo/B": """
            {"name": "B", "path": "/repo/B",
             "dependencies": [{"identity": "c", "type": "fileSystem", "path": "/repo/C"}],
             "products": [{"name": "BLib", "targets": ["BLib"], "type": {"library": ["dynamic"]}}],
             "targets": [
               {"name": "BLib", "type": "library", "path": "Sources/BLib", "sources": ["B.swift"],
                "product_dependencies": ["CLib"]},
               {"name": "BTests", "type": "test", "path": "Tests/BTests", "sources": ["T.swift"],
                "target_dependencies": ["BLib"]}]}
            """,
        "/repo/A/Vendor/D": """
            {"name": "D", "path": "/repo/A/Vendor/D",
             "dependencies": [{"identity": "c", "type": "fileSystem", "path": "/repo/C"},
                              {"identity": "numerics", "type": "sourceControl", "url": "https://example.com/numerics"}],
             "products": [{"name": "DLib", "targets": ["DLib"], "type": {"library": ["automatic"]}}],
             "targets": [
               {"name": "DLib", "type": "library", "path": "Sources/DLib", "sources": ["D.swift"],
                "product_dependencies": ["Numerics"]}]}
            """,
        "/repo/E": """
            {"name": "E", "path": "/repo/E",
             "targets": [{"name": "ETool", "type": "executable", "path": "Sources/ETool", "sources": ["main.swift"]}]}
            """,
        "/repo/C": """
            {"name": "C", "path": "/repo/C",
             "products": [{"name": "CLib", "targets": ["CLib"], "type": {"library": ["automatic"]}}],
             "targets": [{"name": "CLib", "type": "library", "path": "Sources/CLib", "sources": ["C.swift"]}]}
            """,
    ]

    static let dependingManifest = """
        // swift-tools-version:5.9
        import PackageDescription

        let package = Package(
            name: "A",
            dependencies: [.package(path: "../B")],
            targets: [.target(name: "ACore", dependencies: [.product(name: "BLib", package: "B")])]
        )
        """

    static let localManifest = """
        // swift-tools-version:5.9
        import PackageDescription

        let package = Package(
            name: "B",
            products: [.library(name: "BLib", targets: ["BLib"])],
            targets: [.target(name: "BLib")]
        )
        """

    static let describeJSON = """
        {
          "name": "Sample",
          "path": "/pkg",
          "targets": [
            {"name": "my-lib", "c99name": "my_lib", "type": "library", "path": "Sources/my-lib",
             "sources": ["A.swift", "Sub/B.swift"], "target_dependencies": ["Core-Kit"]},
            {"name": "Core-Kit", "type": "regular", "path": "Sources/Core", "sources": ["Core.swift"]},
            {"name": "AppTests", "c99name": "AppTests", "type": "test", "path": "Tests/AppTests", "sources": ["T.swift"]},
            {"name": "Tool", "type": "executable", "path": "Sources/Tool"},
            {"name": "Mac", "type": "macro", "path": "Sources/Mac"},
            {"name": "Plug", "type": "plugin", "path": "Plugins/Plug"},
            {"name": "Snip", "type": "snippet", "path": "Snippets"},
            {"name": "Bin", "type": "binary", "path": "Bin"}
          ]
        }
        """

    static let describeData = Data(Self.describeJSON.utf8)

    static let manifest = """
        // swift-tools-version:5.9
        import PackageDescription

        let package = Package(name: "Tiny", targets: [.target(name: "Tiny")])
        """
}
