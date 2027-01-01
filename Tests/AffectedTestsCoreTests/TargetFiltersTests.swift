import AffectedTestsCore
import Foundation
import Testing

/// The selection per test target, for a runner that starts a `swift test`
/// process for each (row 56).
@Suite struct TargetFiltersTests {
    @Test func eachSelectedTargetHasTheFilterOfItsOwnTests() {
        let selection = Self.selection([Self.featureTests, Self.coreTests])
        #expect(selection.targetFilters(in: Self.root) == [
            .init(target: "Core-Tests", filter: #"^Core_Tests\."#, all: true),
            .init(target: "FeatureTests", filter: #"^FeatureTests\.(?:AddTests)/|^FeatureTests\.(?:freeCheck)\(|^FeatureTests\.(?:Suite/single\(\))(?:/|$)"#, all: false),
        ])
    }

    /// When every test runs, every test target of the package runs whole,
    /// local packages' left out, as `swift test` runs them.
    @Test func whenEveryTestRunsEveryTestTargetRunsWhole() {
        let selection = Selection(runAllReason: "Package.swift changed", changedModules: [], affectedModules: [], testTargets: [], ignoredFiles: [])
        #expect(selection.targetFilters(in: Self.root) == [
            .init(target: "Core-Tests", filter: #"^Core_Tests\."#, all: true),
            .init(target: "FeatureTests", filter: #"^FeatureTests\."#, all: true),
        ])
    }

    @Test func whenNothingRunsNoTargetDoes() {
        #expect(Self.selection([]).targetFilters(in: Self.root).isEmpty)
        let empty = Selection.TestTargetSelection(target: "FeatureTests", moduleName: "FeatureTests", all: false, types: [], functions: [], reasons: [])
        #expect(Self.selection([empty]).targetFilters(in: Self.root).isEmpty)
    }

    @Test func theLinesHoldTheNameATabAndTheFilter() {
        let selection = Self.selection([Self.coreTests])
        #expect(selection.targetLines(in: Self.root) == ["Core-Tests\t^Core_Tests\\."])
    }

    @Test func theJSONLinesHoldOneObjectEach() throws {
        let selection = Self.selection([Self.featureTests, Self.coreTests])
        let lines = try selection.targetJSONLines(in: Self.root)
        #expect(lines[0] == #"{"all":true,"filter":"^Core_Tests\\.","target":"Core-Tests"}"#)
        let decoded = try lines.map { line in
            try JSONDecoder().decode(Selection.TargetFilter.self, from: Data(line.utf8))
        }
        #expect(decoded == selection.targetFilters(in: Self.root))
    }

    static func selection(_ targets: [Selection.TestTargetSelection]) -> Selection {
        Selection(runAllReason: nil, changedModules: ["Core"], affectedModules: ["Core"], testTargets: targets, ignoredFiles: [])
    }

    static let coreTests = Selection.TestTargetSelection(target: "Core-Tests", moduleName: "Core_Tests", all: true, types: [], functions: [], reasons: [])

    static let featureTests = Selection.TestTargetSelection(
        target: "FeatureTests",
        moduleName: "FeatureTests",
        all: false,
        types: ["AddTests"],
        functions: ["freeCheck"],
        tests: ["Suite/single()"],
        reasons: []
    )

    static let root = Project.Unit(
        directory: "/pkg",
        targets: [
            .init(name: "Core", moduleName: "Core", kind: .library, directory: "/pkg/Sources/Core", sources: [], dependencies: []),
            .init(name: "FeatureTests", moduleName: "FeatureTests", kind: .test, directory: "/pkg/Tests/FeatureTests", sources: [], dependencies: ["Core"]),
            .init(name: "Core-Tests", moduleName: "Core_Tests", kind: .test, directory: "/pkg/Tests/CoreTests", sources: [], dependencies: ["Core"]),
        ]
    )
}
