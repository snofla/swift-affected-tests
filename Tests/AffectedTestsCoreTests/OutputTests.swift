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

    /// When every test runs, the files no target owns aren't ignored, and
    /// one of them may be why everything runs (row 85).
    @Test func filesThatRunEverythingAreNotCalledIgnored() {
        let all = Self.selection(runAllReason: "README.md belongs to no target", ignoredFiles: ["README.md", "../AR.md"])
        #expect(all.explanation == "Run all tests: README.md belongs to no target.\nNo target: README.md, ../AR.md")
        let some = Self.selection(ignoredFiles: ["../AR.md"])
        #expect(some.ignoredFilesLine == "Ignored (no target): ../AR.md")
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

    /// A test that reads an ignored file isn't selected, whatever else is,
    /// so the warning names the file when some tests run too (row 76).
    @Test func aSelectionOfSomeTestsWarnsOfTheFilesItIgnored() {
        let target = Selection.TestTargetSelection(target: "CoreTests", moduleName: "CoreTests", all: true, types: [], functions: [], reasons: [])
        let one = Selection(runAllReason: nil, changedModules: ["Core"], affectedModules: ["Core"], testTargets: [target], ignoredFiles: ["../data/expected.txt"])
        #expect(one.ignoredFilesWarning == "warning: 1 changed file belongs to no target and was ignored: ../data/expected.txt")
        let two = Selection(runAllReason: nil, changedModules: ["Core"], affectedModules: ["Core"], testTargets: [target], ignoredFiles: ["a.txt", "b.txt"])
        #expect(two.ignoredFilesWarning == "warning: 2 changed files belong to no target and were ignored: a.txt, b.txt")
    }

    @Test func aSelectionWarnsOfNothingWhenEverythingRunsOrItIgnoredNothing() {
        let everything = Selection(runAllReason: "Package.swift changed", changedModules: [], affectedModules: [], testTargets: [], ignoredFiles: ["README.md"])
        #expect(everything.ignoredFilesWarning == nil)
        #expect(Self.selection(ignoredFiles: []).ignoredFilesWarning == nil)
    }

    /// The explanation and the JSON report the map's paths that match no
    /// file (row 77).
    @Test func theExplanationWarnsOfPathsInTheMapThatMatchNoFile() throws {
        let one = Selection(runAllReason: nil, changedModules: [], affectedModules: [], testTargets: [], ignoredFiles: [], unmatchedPaths: ["../dta/**"])
        #expect(one.explanation == "No tests affected.\nWarning: in .affected-tests.json, the path \"../dta/**\" matches no file")
        let two = Selection(runAllReason: nil, changedModules: [], affectedModules: [], testTargets: [], ignoredFiles: ["x"], unmatchedPaths: ["a", "b"])
        #expect(two.explanation.hasSuffix("Ignored (no target): x\nWarning: in .affected-tests.json, the paths \"a\", \"b\" match no file"))
        #expect(try two.json().contains("\"unmatchedPaths\" : [\n    \"a\",\n    \"b\"\n  ]"))
        #expect(try !Self.selection(ignoredFiles: []).json().contains("unmatchedPaths"))
    }

    @Test func theExplanationWarnsOfNamesInTheMapThatMatchNothing() throws {
        let one = Selection(runAllReason: nil, changedModules: [], affectedModules: [], testTargets: [], ignoredFiles: [], unusedXCTestCases: ["Missing*"])
        #expect(one.explanation.hasSuffix("Warning: in .affected-tests.json's xcTestCases, \"Missing*\" matches no class or extension in the test targets"))
        let two = Selection(runAllReason: nil, changedModules: [], affectedModules: [], testTargets: [], ignoredFiles: [], unusedXCTestCases: ["A", "B"])
        #expect(two.explanation.hasSuffix("\"A\", \"B\" match no class or extension in the test targets"))
        #expect(try two.json().contains("\"unusedXCTestCases\" : [\n    \"A\",\n    \"B\"\n  ]"))
        #expect(try !Self.selection(ignoredFiles: []).json().contains("unusedXCTestCases"))
    }

    @Test func explanationCountsTheSelectedTestDeclarations() {
        let selection = Selection(runAllReason: nil, changedModules: [], affectedModules: [], testTargets: [], ignoredFiles: [], testDeclarations: .init(selected: 739, total: 1_013))
        #expect(selection.explanation == "No tests affected.\nTest declarations selected: 739 of 1,013")
    }

    @Test(arguments: [(0, "0"), (999, "999"), (1_000, "1,000"), (1_013, "1,013"), (1_234_567, "1,234,567")])
    func numbersAreGroupedInThrees(number: Int, text: String) {
        #expect(Selection.grouped(number) == text)
    }

    @Test func jsonHoldsTheCountOnlyOnceCounted() throws {
        let counted = Selection(runAllReason: nil, changedModules: [], affectedModules: [], testTargets: [], ignoredFiles: [], testDeclarations: .init(selected: 2, total: 5))
        let object = try JSONSerialization.jsonObject(with: Data(counted.json().utf8)) as? [String: Any]
        #expect(object?["testDeclarations"] as? [String: Int] == ["selected": 2, "total": 5])
        #expect(try !Self.selection(ignoredFiles: []).json().contains("testDeclarations"))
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
