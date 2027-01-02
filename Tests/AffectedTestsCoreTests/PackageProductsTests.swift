@testable import AffectedTestsCore
import Foundation
import TestSupport
import Testing

/// The products a target uses of packages other than local ones, which a
/// changed pin reaches: from `describe` by their names, from `dump-package`
/// with their packages, and in the model the plugin writes (row 33).
@Suite struct PackageProductsTests {
    /// `describe` names a product, or a plugin, by its name alone; a local
    /// package's product is a dependency on its targets instead.
    @Test func describeGivesTheProductsOfOtherPackagesWithoutTheirPackages() throws {
        let reader = Self.reader(dumping: [:])
        let project = try reader.project(at: "/repo/A")
        #expect(project.target(named: "ACore")?.dependencies == ["BLib"])
        #expect(project.target(named: "ACore")?.packageProducts == [
            .init(name: "ArgumentParser", package: nil),
            .init(name: "Lint", package: nil),
        ])
        #expect(project.target(named: "BLib")?.packageProducts == [.init(name: "Collections", package: nil)])
    }

    /// `dump-package`, in each unit's folder, names the package of each
    /// product and plugin as the manifest does: by `package:`, by the name
    /// the manifest gives it, or, for a name alone, by the package of that
    /// name. A name alone that is a target of the package's own is none, and
    /// so is a product of a local package.
    @Test func dumpPackageNamesThePackageOfEachProduct() throws {
        let reader = Self.reader(dumping: ["/repo/A": Self.dumpA, "/repo/B": Self.dumpB])
        let project = try reader.namingPackages(of: try reader.project(at: "/repo/A"))
        #expect(project.target(named: "ACore")?.packageProducts == [
            .init(name: "ArgumentParser", package: "swift-argument-parser"),
            .init(name: "Logging", package: "swift-log"),
            .init(name: "Unknown", package: nil),
            .init(name: "Lint", package: "swift-lint"),
        ])
        #expect(project.target(named: "BLib")?.packageProducts == [.init(name: "Collections", package: "swift-collections")])
        #expect(project.units.map(\.name) == ["B"])
    }

    /// A target that `dump-package` doesn't list keeps what `describe` gave,
    /// and a folder where it fails fails the read.
    @Test func aTargetThatDumpPackageDoesntListKeepsItsProducts() throws {
        let reader = Self.reader(dumping: ["/repo/A": #"{"targets": [], "dependencies": []}"#, "/repo/B": Self.dumpB])
        let project = try reader.namingPackages(of: try reader.project(at: "/repo/A"))
        #expect(project.target(named: "ACore")?.packageProducts.map(\.package) == [nil, nil])
        let failing = Self.reader(dumping: ["/repo/A": Self.dumpA])
        #expect(throws: CocoaError.self) {
            try failing.namingPackages(of: try failing.project(at: "/repo/A"))
        }
        let malformed = Self.reader(dumping: ["/repo/A": #"{"targets": [], "dependencies": [{}]}"#, "/repo/B": Self.dumpB])
        #expect(throws: DecodingError.self) {
            try malformed.namingPackages(of: try malformed.project(at: "/repo/A"))
        }
    }

    /// The model writes a target's products of other packages only when it
    /// has some, and reads a model without them, as the plugin wrote before
    /// row 33.
    @Test func theModelWritesAndReadsTheProductsOfOtherPackages() throws {
        let plain = Project.Target(name: "Core", moduleName: "Core", kind: .library, directory: "/pkg/Sources/Core", sources: [], dependencies: [])
        let using = plain.with(packageProducts: [.init(name: "Kit", package: "swift-kit", reaches: ["swift-log"])])
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        #expect(!String(decoding: try encoder.encode(plain), as: UTF8.self).contains("packageProducts"))
        let json = String(decoding: try encoder.encode(using), as: UTF8.self)
        #expect(json.contains(#""packageProducts":[{"name":"Kit","package":"swift-kit","reaches":["swift-log"]}]"#))
        let model = Project.Model(root: Project.Unit(directory: "/pkg", targets: [plain, using.normalized()]))
        #expect(try Project.Model(modelFile: try JSONEncoder().encode(model)) == model)
    }

    /// Runs `swift package dump-package` on a package of its own, offline:
    /// it reads the manifest alone, without resolving.
    @Test func dumpPackageReadsAManifestWithSwiftPM() throws {
        let directory = try TemporaryDirectory()
        defer {
            directory.remove()
        }
        try directory.write(PinFixtures.remoteManifest(), to: "Package.swift")
        try directory.write("public let core = 1\n", to: "Sources/Core/Core.swift")
        let reader = Project.SwiftPackageReader()
        let project = try reader.namingPackages(of: try reader.project(at: directory.path))
        #expect(project.target(named: "Core")?.packageProducts == [.init(name: "Kit", package: "swift-kit")])
    }

    /// A reader of `describes`' packages, with `dumps` as what
    /// `dump-package` writes in each folder.
    static func reader(dumping dumps: [String: String]) -> Project.SwiftPackageReader {
        Project.SwiftPackageReader(
            describe: { directory in
                guard let json = Self.describes[directory] else {
                    throw CocoaError(.fileNoSuchFile)
                }
                return Data(json.utf8)
            },
            dumpPackage: { directory in
                guard let json = dumps[directory] else {
                    throw CocoaError(.fileNoSuchFile)
                }
                return Data(json.utf8)
            }
        )
    }

    /// A, which depends on B by path, and on packages from URLs.
    static let describes = [
        "/repo/A": """
            {"name": "A", "path": "/repo/A", "dependencies": [{"type": "fileSystem", "path": "/repo/B"}],
             "targets": [
               {"name": "ACore", "type": "library", "path": "Sources/ACore",
                "product_dependencies": ["ArgumentParser", "BLib", "Lint"]},
               {"name": "ATests", "type": "test", "path": "Tests/ATests", "target_dependencies": ["ACore"]}
             ]}
            """,
        "/repo/B": """
            {"name": "B", "path": "/repo/B", "products": [{"name": "BLib", "targets": ["BLib"], "type": {"library": ["automatic"]}}],
             "targets": [{"name": "BLib", "type": "library", "path": "Sources/BLib", "product_dependencies": ["Collections"]}]}
            """,
    ]

    /// What `dump-package` writes for A, as measured with Swift 6.2, with a
    /// product of a package that the manifest names by the name it gives it,
    /// and one of a package it doesn't depend on, which doesn't resolve.
    static let dumpA = """
        {"targets": [
           {"name": "ACore", "dependencies": [
              {"product": ["ArgumentParser", "swift-argument-parser", null, null]},
              {"byName": ["Logging", null]},
              {"product": ["BLib", "B", null, null]},
              {"product": ["Unknown", "nowhere", null, null]}
            ], "pluginUsages": [{"plugin": ["Lint", "swift-lint"]}]},
           {"name": "ATests", "dependencies": [{"byName": ["ACore", null]}, {"target": ["ACore", null]}]}
         ],
         "dependencies": [
           {"sourceControl": [{"identity": "swift-argument-parser", "location": {"remote": [{"urlString": "https://example.com/swift-argument-parser"}]}}]},
           {"sourceControl": [{"identity": "swift-log", "nameForTargetDependencyResolutionOnly": "Logging"}]},
           {"registry": [{"identity": "swift-lint"}]},
           {"fileSystem": [{"identity": "b", "path": "/repo/B"}]}
         ]}
        """

    static let dumpB = """
        {"targets": [{"name": "BLib", "dependencies": [{"product": ["Collections", null, null, null]}]}],
         "dependencies": [{"sourceControl": [{"identity": "swift-collections", "nameForTargetDependencyResolutionOnly": "Collections"}]}]}
        """
}
