@testable import AffectedTestsCore
import Foundation
import Testing

/// The package's products that a change reaches, which a runner reads to
/// build the apps that link them (row 98), in `SelectorTests`' package
/// layout with a product for each library, one for the executable `App`,
/// and one of two targets.
@Suite struct AffectedProductsTests {
    @Test func aChangedTargetListsEachProductOfItOrOfWhatDependsOnIt() throws {
        let selection = Self.select(["/pkg/Sources/Core/Core.swift"])
        #expect(selection.affectedModules == ["App", "Core", "Feature"])
        #expect(selection.affectedProducts == ["CoreKit", "FeatureKit", "app", "Bundle"])
    }

    @Test func aProductIsAffectedWhenAnyOfItsTargetsIs() {
        let selection = Self.select(["/pkg/Sources/Other/Other.swift"])
        #expect(selection.affectedProducts == ["OtherKit", "Bundle"])
    }

    @Test func aChangedTestTargetAffectsNoProduct() {
        let selection = Self.select(["/pkg/Tests/CoreTests/CoreTests.swift"])
        #expect(selection.testTargets.map(\.target) == ["CoreTests"])
        #expect(selection.affectedProducts.isEmpty)
    }

    @Test func whenEveryTestRunsEveryProductIsAffected() {
        let selection = Self.select(["/pkg/Package.swift"])
        #expect(selection.runAllReason == "Package.swift changed")
        #expect(selection.affectedProducts == ["CoreKit", "FeatureKit", "app", "OtherKit", "Bundle"])
    }

    /// In a model that doesn't list plugins, a changed executable may be a
    /// build-tool plugin's tool, and every test target runs whole; so every
    /// product may be built with it (row 32).
    @Test func aFileThatMayBeAPluginsAffectsEveryProduct() {
        let selection = Self.select(["/pkg/Sources/App/main.swift"], pluginsUnlisted: true)
        #expect(selection.pluginFiles == ["Sources/App/main.swift"])
        #expect(selection.affectedProducts == ["CoreKit", "FeatureKit", "app", "OtherKit", "Bundle"])
        let listed = Self.select(["/pkg/Sources/App/main.swift"])
        #expect(listed.affectedProducts == ["app"])
    }

    /// A change in a package the root depends on by path reaches the root's
    /// products through the targets that use it; the dependency's own
    /// products aren't listed.
    @Test func aChangeInALocalPackageListsTheRootsProductsItReaches() {
        let library = Project.Target(name: "BLib", moduleName: "BLib", kind: .library, directory: "/B/Sources/BLib", sources: ["/B/Sources/BLib/BLib.swift"], dependencies: [])
        let unit = Project.Unit(directory: "/B", targets: [library], products: [.init(name: "BKit", targets: ["BLib"])])
        let targets = Self.unit.targets.map { target in
            target.name == "Other" ? target.with(dependencies: ["BLib"]) : target
        }
        let root = Project.Unit(directory: Self.unit.directory, targets: targets, products: Self.unit.products)
        let selector = Selector(project: Project.Model(root: root, units: [unit])) { path in
            SelectorTests.files[path].map(TokenScanner.scan)
        }
        let selection = selector.select(changedFiles: ["/B/Sources/BLib/BLib.swift"])
        #expect(selection.affectedProducts == ["OtherKit", "Bundle"])
    }

    /// A model written before row 98 has no products, so none is listed,
    /// even when every test runs.
    @Test func aModelWithoutProductsListsNone() {
        let selector = Selector(project: Project.Model(root: SelectorTests.unit)) { path in
            SelectorTests.files[path].map(TokenScanner.scan)
        }
        #expect(selector.select(changedFiles: ["/pkg/Sources/Core/Core.swift"]).affectedProducts.isEmpty)
        #expect(selector.select(changedFiles: ["/pkg/Package.swift"]).affectedProducts.isEmpty)
    }

    @Test func theJSONListsTheAffectedProducts() throws {
        let selection = Self.select(["/pkg/Sources/Other/Other.swift"])
        let decoded = try JSONSerialization.jsonObject(with: Data(try selection.json().utf8))
        let object = try #require(decoded as? [String: Any])
        #expect(object["affectedProducts"] as? [String] == ["OtherKit", "Bundle"])
        let none = try JSONSerialization.jsonObject(with: Data(try Self.select(["/pkg/Tests/CoreTests/CoreTests.swift"]).json().utf8))
        #expect((none as? [String: Any])?["affectedProducts"] as? [String] == [])
    }

    @Test func theExplanationSaysTheAffectedProductsWhenThereAreAny() {
        let selection = Self.select(["/pkg/Sources/Other/Other.swift"])
        let lines = selection.explanation.split(separator: "\n").map(String.init)
        #expect(lines.prefix(2) == ["Changed modules: Other", "Products affected: OtherKit, Bundle"])
        let none = Self.select(["/pkg/Tests/CoreTests/CoreTests.swift"])
        #expect(!none.explanation.contains("Products affected"))
    }

    static func select(_ files: [String], pluginsUnlisted: Bool = false) -> Selection {
        let selector = Selector(project: Project.Model(root: Self.unit, pluginsUnlisted: pluginsUnlisted)) { path in
            SelectorTests.files[path].map(TokenScanner.scan)
        }
        return selector.select(changedFiles: files)
    }

    static let unit = Project.Unit(
        directory: SelectorTests.unit.directory,
        targets: SelectorTests.unit.targets,
        products: [
            .init(name: "CoreKit", targets: ["Core"]),
            .init(name: "FeatureKit", targets: ["Feature"]),
            .init(name: "app", targets: ["App"]),
            .init(name: "OtherKit", targets: ["Other"]),
            .init(name: "Bundle", targets: ["Feature", "Other"]),
        ]
    )
}
