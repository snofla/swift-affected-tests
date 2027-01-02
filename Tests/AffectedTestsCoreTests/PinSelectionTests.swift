@testable import AffectedTestsCore
import Foundation
import Testing

/// What a changed `Package.resolved` selects: the targets its changed pins
/// reach, in `SelectorTests`' package layout, where `Core` uses a product of
/// swift-algorithms, which depends on swift-numerics, `Other` one of
/// swift-argument-parser, and `CoreTests` one of swift-snapshot-testing,
/// which depends on swift-custom-dump (row 33).
@Suite struct PinSelectionTests {
    @Test func aPinSelectsTheTargetsThatUseItsPackage() {
        let selection = Self.select(.packages(["swift-argument-parser"]))
        #expect(selection.runAllReason == nil)
        #expect(selection.changedModules == ["Other"])
        #expect(selection.changedPins == [Selection.ChangedPin(package: "swift-argument-parser", targets: ["Other"])])
        #expect(selection.filterRegex == #"^FeatureTests\.(?:OtherTests)/"#)
        #expect(selection.explanation.contains("Changed pins in Package.resolved: swift-argument-parser (Other)\nChanged modules: Other"))
        #expect(selection.pinsWarning == nil)
    }

    /// A pin reaches a target through a product whose package depends on
    /// it, as the plugin's model gives it.
    @Test func aPinReachesTheTargetsWhoseProductsPackagesDependOnIt() {
        let selection = Self.select(.packages(["swift-numerics"]))
        #expect(selection.changedModules == ["Core"])
        #expect(selection.affectedModules == ["App", "Core", "Feature"])
        #expect(selection.testTargets.map(\.target) == ["CoreTests", "FeatureTests"])
    }

    /// A test target that uses a product the pin reaches runs whole.
    @Test(arguments: [
        ("swift-snapshot-testing", "SnapshotTesting"),
        ("swift-custom-dump", "SnapshotTesting"),
    ])
    func aTestTargetThatUsesAProductThePinReachesRunsWhole(package: String, uses: String) {
        let selection = Self.select(.packages([package]))
        #expect(selection.changedModules == [])
        #expect(selection.testTargets.map(\.target) == ["CoreTests"])
        #expect(selection.testTargets[0].all)
        #expect(selection.testTargets[0].reasons == ["Package.resolved changed the pin of \(package), which the target uses through \(uses); running the whole target"])
    }

    /// Where the model gives what each product's package depends on, a pin
    /// that no target reaches may be a plugin's, which no target shows.
    @Test func aPinThatNoTargetReachesRunsEverything() {
        let selection = Self.select(.packages(["swift-argument-parser", "swift-lint"]))
        #expect(selection.runAllReason == "Package.resolved changed the pin of swift-lint, which no target reaches through the products it uses; a target may use a plugin of it")
        #expect(selection.changedPins == nil)
    }

    /// Where it doesn't, as `describe` doesn't, a pin may reach any target
    /// that uses another package's product: their subgraph runs, and a
    /// warning says so, as for an ambiguous dependency.
    @Test func withoutWhatPackagesDependOnAPinRunsTheSubgraph() {
        let selection = Self.select(.packages(["swift-numerics"]), unit: Self.unit(reaches: nil))
        let reason = "Package.resolved changed the pin of swift-numerics, and the model doesn't give what packages depend on, so which of the targets that use another package's products it reaches is unknown"
        #expect(selection.runAllReason == nil)
        #expect(selection.changedModules == [])
        #expect(selection.changedPins == [Selection.ChangedPin(package: "swift-numerics", targets: ["Core", "CoreTests", "Other"], isSubgraph: true)])
        #expect(selection.testTargets.map(\.target) == ["CoreTests", "FeatureTests"])
        #expect(selection.testTargets.map(\.all) == [true, true])
        #expect(selection.testTargets.map(\.reasons) == [["\(reason); running the whole target"], ["\(reason); running the whole target"]])
        #expect(selection.pinsWarning == "warning: \(reason): the test targets that depend on Core, CoreTests, Other run whole")
        #expect(selection.explanation.contains("Changed pins in Package.resolved: swift-numerics (the subgraph of Core, CoreTests, Other)"))
    }

    /// A pin that a target names runs the subgraph too: swift-algorithms,
    /// which `Core` uses, may depend on swift-argument-parser, which `Other`
    /// names, and selecting `Other` alone would miss `Core`'s tests (row 96).
    @Test func withoutWhatPackagesDependOnAPinThatATargetNamesRunsTheSubgraph() {
        let selection = Self.select(.packages(["swift-argument-parser"]), unit: Self.unit(reaches: nil))
        #expect(selection.changedModules == [])
        #expect(selection.changedPins == [Selection.ChangedPin(package: "swift-argument-parser", targets: ["Core", "CoreTests", "Other"], isSubgraph: true)])
        #expect(selection.testTargets.map(\.target) == ["CoreTests", "FeatureTests"])
        #expect(selection.testTargets.map(\.all) == [true, true])
    }

    /// A product whose package is unknown has no reach either, though every
    /// other product's is known.
    @Test func aProductWhosePackageIsUnknownRunsTheSubgraph() {
        let known = Self.unit(reaches: [])
        let core = known.targets[0].with(packageProducts: [.init(name: "Algorithms", package: nil)])
        let unit = Project.Unit(directory: SelectorTests.root, targets: [core] + known.targets.dropFirst())
        let selection = Self.select(.packages(["swift-argument-parser"]), unit: unit)
        #expect(selection.runAllReason == nil)
        #expect(selection.changedPins?.map(\.isSubgraph) == [true])
        #expect(selection.changedPins?.first?.targets == ["Core", "CoreTests", "Other"])
    }

    @Test func aChangeWhosePinsAreUnknownRunsEverythingForItsReason() {
        let selection = Self.select(.unknown(reason: "its version 4 isn't one that can be read"))
        #expect(selection.runAllReason == "Package.resolved changed, and its version 4 isn't one that can be read")
    }

    /// A change that moves no pin, such as one to `originHash` alone,
    /// selects nothing; another change that runs every test names no pins.
    @Test func aChangeThatMovesNoPinSelectsNothing() {
        let selection = Self.select(.packages([]))
        #expect(selection.runsNothing)
        #expect(selection.changedPins == nil)
        #expect(Self.select(.packages([]), unit: Self.unit(reaches: nil)).runsNothing)
        let everything = Self.select(.packages(["swift-argument-parser"]), also: ["/pkg/Package.swift"])
        #expect(everything.runAllReason == "Package.swift changed")
        #expect(everything.changedPins == nil)
    }

    /// What `select` selects when the root's `Package.resolved` changes, with
    /// `change`, and `also` those files, in `unit`.
    static func select(_ change: ResolvedPins.Change, unit: Project.Unit = Self.unit(reaches: []), also: [String] = []) -> Selection {
        let options = AffectedTestsCore.Selector.Options(pinChange: change)
        let selector = Selector(project: Project.Model(root: unit), options: options) { path in
            SelectorTests.files[path].map(TokenScanner.scan)
        }
        return selector.select(changedFiles: ["/pkg/Package.resolved"] + also)
    }

    /// `SelectorTests`' package layout, with the products of other packages
    /// its targets use, each of whose packages depends on `reaches` and one
    /// more, or nothing says on which when `reaches` is nil.
    static func unit(reaches: [String]?) -> Project.Unit {
        let products: [String: Project.Target.PackageProduct] = [
            "Core": .init(name: "Algorithms", package: "swift-algorithms", reaches: reaches.map { $0 + ["swift-numerics"] }),
            "Other": .init(name: "ArgumentParser", package: "swift-argument-parser", reaches: reaches),
            "CoreTests": .init(name: "SnapshotTesting", package: "swift-snapshot-testing", reaches: reaches.map { $0 + ["swift-custom-dump"] }),
        ]
        let targets = SelectorTests.unit.targets.map { target in
            products[target.name].map { target.with(packageProducts: [$0]) } ?? target
        }
        return Project.Unit(directory: SelectorTests.root, targets: targets)
    }
}
