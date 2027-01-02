@testable import AffectedTestsCore
import Foundation
import TestSupport
import Testing

@Suite struct SwiftPackageReaderTests {
    @Test func aDescriptionMakesPathsAbsoluteAndKeepsDependencies() throws {
        let unit = try Project.SwiftPackageReader.unit(describeJSON: Self.describeData)
        #expect(unit.directory == "/pkg")
        let library = try #require(unit.target(named: "my-lib"))
        let expected = Project.Target(
            name: "my-lib",
            moduleName: "my_lib",
            kind: .library,
            directory: "/pkg/Sources/my-lib",
            sources: ["/pkg/Sources/my-lib/A.swift", "/pkg/Sources/my-lib/Sub/B.swift"],
            dependencies: ["Core-Kit"]
        )
        #expect(library == expected)
    }

    @Test func aDescriptionDerivesAMissingModuleName() throws {
        let unit = try Project.SwiftPackageReader.unit(describeJSON: Self.describeData)
        let core = try #require(unit.target(named: "Core-Kit"))
        #expect(core.moduleName == "Core_Kit")
        #expect(core.dependencies.isEmpty)
    }

    @Test func aDescriptionMapsTargetTypesToKinds() throws {
        let unit = try Project.SwiftPackageReader.unit(describeJSON: Self.describeData)
        let kinds = unit.targets.map(\.kind)
        #expect(kinds == [.library, .library, .test, .executable, .macro, .plugin, .snippet, .other])
    }

    @Test func aDescriptionMarksTheTargetsOfADynamicLibrary() throws {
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
        let unit = try Project.SwiftPackageReader.unit(describeJSON: Data(json.utf8))
        #expect(unit.targets.map(\.isInDynamicLibrary) == [true, false, false, false])
        #expect(unit.targets.map(\.runsOnItsOwn) == [true, false, false, true])
        let withoutProducts = try Project.SwiftPackageReader.unit(describeJSON: Self.describeData)
        #expect(withoutProducts.targets.map(\.isInDynamicLibrary) == Array(repeating: false, count: 8))
    }

    @Test func aDescriptionKeepsItsProductsInOrder() throws {
        let json = """
            {"name": "P", "path": "/pkg",
             "targets": [{"name": "Core", "type": "library", "path": "Sources/Core"}],
             "products": [
               {"name": "Kit", "type": {"library": ["automatic"]}, "targets": ["Core", "UI"]},
               {"name": "tool", "type": {"executable": null}, "targets": ["tool"]}
             ]}
            """
        let unit = try Project.SwiftPackageReader.unit(describeJSON: Data(json.utf8))
        #expect(unit.products == [.init(name: "Kit", targets: ["Core", "UI"]), .init(name: "tool", targets: ["tool"])])
        #expect(try Project.SwiftPackageReader.unit(describeJSON: Self.describeData).products.isEmpty)
    }

    @Test func aDescriptionThatIsNotJSONThrows() {
        #expect(throws: (any Error).self) {
            try Project.SwiftPackageReader.unit(describeJSON: Data("warning: x\n{}".utf8))
        }
    }

    @Test(arguments: [
        ("warning: old toolchain\n{\"name\": \"A\"}\n", "{\"name\": \"A\"}\n"),
        ("{}", "{}"),
        ("no JSON here", "no JSON here"),
    ])
    func jsonInDescribeOutputStartsAtTheFirstBrace(output: String, expected: String) {
        let json = Project.SwiftPackageReader.json(inDescribeOutput: output)
        #expect(String(decoding: json, as: UTF8.self) == expected)
    }

    @Test func readsAPackageWithSwiftPM() throws {
        let directory = try TemporaryDirectory()
        defer {
            directory.remove()
        }
        try directory.write(Self.manifest, to: "Package.swift")
        let source = try directory.write("public let tiny = 1\n", to: "Sources/Tiny/Tiny.swift")
        let project = try Project.SwiftPackageReader().project(at: directory.path)
        let tiny = try #require(project.root.target(named: "Tiny"))
        #expect(project.root.directory == directory.path)
        #expect(project.units.isEmpty)
        #expect(tiny.kind == .library)
        #expect(tiny.sources == [source])
    }

    @Test func readingOutsideAPackageThrows() throws {
        let directory = try TemporaryDirectory()
        defer {
            directory.remove()
        }
        #expect(throws: ShellError.self) {
            try Project.SwiftPackageReader().project(at: directory.path)
        }
    }

    @Test func readsEachLocalPackageOnceAsAUnitAndResolvesTheirProducts() throws {
        let reader = Project.SwiftPackageReader { directory in
            guard let json = Self.localDescribes[directory] else {
                throw CocoaError(.fileNoSuchFile)
            }
            return Data(json.utf8)
        }
        let project = try reader.project(at: "/repo/A")
        #expect(project.root == Project.Unit(name: "A", directory: "/repo/A", targets: project.root.targets))
        #expect(project.units.map(\.name) == ["B", "D", "E", "C"])
        #expect(project.units.map(\.directory) == ["/repo/B", "/repo/A/Vendor/D", "/repo/E", "/repo/C"])
        #expect(project.units.map(\.kind) == [.package, .package, .package, .package])
        #expect(project.target(named: "ACore")?.dependencies == ["APlain", "BLib", "DLib"])
        #expect(project.target(named: "BLib")?.dependencies == ["CLib"])
        #expect(project.target(named: "BLib")?.directory == "/repo/B/Sources/BLib")
        #expect(project.target(named: "BLib")?.isInDynamicLibrary == true)
        #expect(project.target(named: "ETool")?.kind == .executable)
        // A local package's test targets are left out, and a product of a
        // package fetched from a URL names no target.
        #expect(project.target(named: "BTests") == nil)
        #expect(project.target(named: "DLib")?.dependencies == [])
        #expect(project.ambiguities.isEmpty)
    }

    /// `describe` gives a product dependency by its name alone, as measured
    /// with Swift 6.2: which of two products of that name a target uses is
    /// unknown, and the project says so.
    @Test(arguments: [
        (["Shared"], ["BShared", "CShared"], [Self.sharedAmbiguity]),
        ([], [], []),
    ])
    func aProductNameInTwoLocalPackagesThatATargetUsesIsAnAmbiguity(used: [String], dependencies: [String], ambiguities: [Project.Ambiguity]) throws {
        let reader = Project.SwiftPackageReader { directory in
            guard let json = Self.sharedDescribes(using: used)[directory] else {
                throw CocoaError(.fileNoSuchFile)
            }
            return Data(json.utf8)
        }
        let project = try reader.project(at: "/repo/A")
        #expect(project.ambiguities == ambiguities)
        #expect(project.target(named: "ACore")?.dependencies == dependencies)
    }

    @Test func aPackageThatCannotBeDescribedFailsTheRead() {
        let reader = Project.SwiftPackageReader { directory in
            guard directory == "/repo/A" else {
                throw CocoaError(.fileNoSuchFile)
            }
            return Data(try #require(Self.localDescribes[directory]).utf8)
        }
        #expect(throws: CocoaError.self) {
            try reader.project(at: "/repo/A")
        }
    }

    @Test func readsALocalPackageWithSwiftPM() throws {
        let directory = try TemporaryDirectory()
        defer {
            directory.remove()
        }
        try directory.write(Self.dependingManifest, to: "A/Package.swift")
        try directory.write("import BLib\n", to: "A/Sources/ACore/A.swift")
        try directory.write(Self.localManifest, to: "B/Package.swift")
        let source = try directory.write("public let b = 1\n", to: "B/Sources/BLib/B.swift")
        let project = try Project.SwiftPackageReader().project(at: directory.path + "/A")
        #expect(project.root.directory == directory.path + "/A")
        #expect(project.units.map(\.directory) == [directory.path + "/B"])
        #expect(project.target(named: "ACore")?.dependencies == ["BLib"])
        #expect(project.target(named: "BLib")?.sources == [source])
    }

    /// A depends on B and C, which each have a product named Shared, and
    /// ACore uses the products named in `used`.
    static func sharedDescribes(using used: [String]) -> [String: String] {
        let products = used.map { name in
            "\"\(name)\""
        }
        let shared = { (name: String) in
            """
            {"name": "\(name)", "path": "/repo/\(name)",
             "products": [{"name": "Shared", "targets": ["\(name)Shared"], "type": {"library": ["automatic"]}}],
             "targets": [{"name": "\(name)Shared", "type": "library", "path": "Sources/\(name)Shared"}]}
            """
        }
        let a = """
            {"name": "A", "path": "/repo/A",
             "dependencies": [{"identity": "b", "type": "fileSystem", "path": "/repo/B"},
                              {"identity": "c", "type": "fileSystem", "path": "/repo/C"}],
             "targets": [{"name": "ACore", "type": "library", "path": "Sources/ACore",
                          "product_dependencies": [\(products.joined(separator: ", "))]}]}
            """
        return ["/repo/A": a, "/repo/B": shared("B"), "/repo/C": shared("C")]
    }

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

    /// What `swift package describe` gives in each folder: A depends on B and
    /// on D, inside its own folder, and on E, which has no products, by path;
    /// B and D depend on C, and D on a package fetched from a URL.
    static let sharedAmbiguity = Project.Ambiguity(
        target: "ACore",
        candidates: ["BShared", "CShared"],
        reason: "the product Shared, which ACore uses, is in more than one local package (../B, ../C), so which one it uses is unknown"
    )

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
}
