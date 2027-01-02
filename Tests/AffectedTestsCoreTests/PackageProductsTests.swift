@testable import AffectedTestsCore
import Foundation
import TestSupport
import Testing

/// The products a target uses of packages other than local ones, which a
/// changed pin reaches: from `describe` by their names, and in the model the
/// plugin writes (row 33).
@Suite struct PackageProductsTests {
    /// `describe` names a product, or a plugin, by its name alone; a local
    /// package's product is a dependency on its targets instead.
    @Test func describeGivesTheProductsOfOtherPackagesWithoutTheirPackages() throws {
        let project = try Self.reader.project(at: "/repo/A")
        #expect(project.target(named: "ACore")?.dependencies == ["BLib"])
        #expect(project.target(named: "ACore")?.packageProducts == [
            .init(name: "ArgumentParser", package: nil),
            .init(name: "Lint", package: nil),
        ])
        #expect(project.target(named: "BLib")?.packageProducts == [.init(name: "Collections", package: nil)])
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

    /// A reader of `describes`' packages.
    static let reader = Project.SwiftPackageReader { directory in
        guard let json = Self.describes[directory] else {
            throw CocoaError(.fileNoSuchFile)
        }
        return Data(json.utf8)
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
}
