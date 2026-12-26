@testable import AffectedTestsCore
import Foundation
import TestSupport
import Testing

@Suite struct SwiftPackageReaderTests {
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
}
