@testable import AffectedTestsCore
import Foundation
import Testing

@Suite struct OutputTests {
    @Test func runAllSelectsEverything() {
        let selection = Self.selection(runAllReason: "Package.swift changed")
        #expect(selection.filterRegex == nil)
        #expect(selection.swiftTestArguments.isEmpty)
        #expect(!selection.runsNothing)
        #expect(selection.explanation == "Run all tests: Package.swift changed.")
    }

    @Test func noTestTargetsSelectsNothing() {
        let selection = Self.selection(changedModules: ["App"], affectedModules: ["App"])
        #expect(selection.filterRegex == nil)
        #expect(selection.swiftTestArguments == ["--skip", ".*"])
        #expect(selection.runsNothing)
        #expect(selection.explanation == "No tests affected.\nChanged modules: App")
    }

    @Test func aSubsetIsFilteredByTypesFunctionsAndWholeTargets() {
        let selection = Self.selection(
            changedModules: ["Core"],
            affectedModules: ["Core", "Feature"],
            testTargets: [Self.coreTests, Self.featureTests]
        )
        let regex = #"^CoreTests\.(?:AddTests|Sub\.Tests)/|^CoreTests\.(?:freeAdd)\(|^FeatureTests\."#
        #expect(selection.filterRegex == regex)
        #expect(selection.swiftTestArguments == ["--filter", regex])
        #expect(selection.explanation == """
            Changed modules: Core
            Affected through dependencies: Feature
            CoreTests: AddTests, Sub.Tests, freeAdd()
              - Tests/CoreTests/CoreTests.swift: imports Core
            FeatureTests: all tests
              - Tests/FeatureTests/Fixtures.swift: helper file changed
            """)
    }

    @Test(arguments: [1, 10])
    func explanationListsUpToTenIgnoredFilesInFull(count: Int) {
        let ignored = (1...count).map { number in
            "file\(number).md"
        }
        let selection = Self.selection(ignoredFiles: ignored)
        let shown = ignored.joined(separator: ", ")
        #expect(selection.explanation == "No tests affected.\nIgnored (no target): \(shown)")
    }

    @Test func aSelectionOfNothingWarnsOfTheFileItIgnored() {
        let selection = Self.selection(ignoredFiles: ["README.md"])
        #expect(selection.ignoredFilesWarning == "warning: no tests selected; 1 changed file belongs to no target and was ignored: README.md")
    }

    @Test func aSelectionOfNothingWarnsOfTenIgnoredFilesAndCountsTheRest() {
        let ignored = (1...12).map { number in
            "doc\(number).md"
        }
        let selection = Self.selection(ignoredFiles: ignored)
        let shown = ignored.prefix(10).joined(separator: ", ")
        #expect(selection.ignoredFilesWarning == "warning: no tests selected; 12 changed files belong to no target and were ignored: \(shown) and 2 more")
    }

    @Test func aSelectionWarnsOfNothingWhenItRunsSomethingOrIgnoredNothing() {
        let target = Selection.TestTargetSelection(target: "CoreTests", moduleName: "CoreTests", all: true, types: [], functions: [], reasons: [])
        let running = Selection(runAllReason: nil, changedModules: ["Core"], affectedModules: ["Core"], testTargets: [target], ignoredFiles: ["README.md"])
        let everything = Selection(runAllReason: "Package.swift changed", changedModules: [], affectedModules: [], testTargets: [], ignoredFiles: ["README.md"])
        #expect(running.ignoredFilesWarning == nil)
        #expect(everything.ignoredFilesWarning == nil)
        #expect(Self.selection(ignoredFiles: []).ignoredFilesWarning == nil)
    }

    @Test func explanationListsTenIgnoredFilesAndCountsTheRest() {
        let ignored = (1...12).map { number in
            "file\(number).md"
        }
        let selection = Self.selection(ignoredFiles: ignored)
        let shown = ignored.prefix(10).joined(separator: ", ")
        #expect(selection.explanation == "No tests affected.\nIgnored (no target): \(shown) and 2 more")
    }

    @Test func jsonAddsTheFilterAndTheArgumentsToTheSelection() throws {
        let selection = Self.selection(changedModules: ["Core"], affectedModules: ["Core"], testTargets: [Self.coreTests])
        let json = try selection.json()
        let decoded = try JSONSerialization.jsonObject(with: Data(json.utf8))
        let object = try #require(decoded as? [String: Any])
        #expect(object["filter"] as? String == selection.filterRegex)
        #expect(object["swiftTestArguments"] as? [String] == selection.swiftTestArguments)
        #expect(object["changedModules"] as? [String] == ["Core"])
        let selectionDecoded = try JSONDecoder().decode(Selection.self, from: Data(json.utf8))
        #expect(selectionDecoded == selection)
    }

    @Test func jsonWritesANullFilterWhenEverythingRuns() throws {
        let selection = Self.selection(runAllReason: "Package.swift changed")
        let json = try selection.json()
        let decoded = try JSONSerialization.jsonObject(with: Data(json.utf8))
        let object = try #require(decoded as? [String: Any])
        #expect(object["filter"] is NSNull)
        #expect(object["runAllReason"] as? String == "Package.swift changed")
    }

    /// A selection with the given parts, and none of the others.
    static func selection(
        runAllReason: String? = nil,
        changedModules: [String] = [],
        affectedModules: [String] = [],
        testTargets: [Selection.TestTargetSelection] = [],
        ignoredFiles: [String] = []
    ) -> Selection {
        Selection(
            runAllReason: runAllReason,
            changedModules: changedModules,
            affectedModules: affectedModules,
            testTargets: testTargets,
            ignoredFiles: ignoredFiles
        )
    }

    static let coreTests = Selection.TestTargetSelection(
        target: "CoreTests",
        moduleName: "CoreTests",
        all: false,
        types: ["AddTests", "Sub.Tests"],
        functions: ["freeAdd"],
        reasons: ["Tests/CoreTests/CoreTests.swift: imports Core"]
    )

    static let featureTests = Selection.TestTargetSelection(
        target: "FeatureTests",
        moduleName: "FeatureTests",
        all: true,
        types: [],
        functions: [],
        reasons: ["Tests/FeatureTests/Fixtures.swift: helper file changed"]
    )
}
