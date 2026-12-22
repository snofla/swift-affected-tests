@testable import AffectedTestsCore
import TestSupport
import Testing

/// What every scanner shares through `SourceScanning`, shown with
/// `LineScanner`.
@Suite struct SourceScanningTests {
    @Test func scanPutsTogetherEveryKindOfFact() {
        let facts = LineScanner.scan("uses Core\nuses Feature\nsuite CoreTests\ntest checks\nhelper makeCore\n")
        let expected = SourceFacts(
            imports: ["Core", "Feature"],
            topLevelTypes: ["CoreTests"],
            freeTestFunctions: ["checks"],
            declaresTests: true,
            declaresHelpers: true
        )
        #expect(facts == expected)
    }

    @Test func eachKindOfFactIsFoundInTheSameParse() {
        let parsed = LineScanner.parse("uses Core\ntest checks\n")
        let declarations = TestDeclarations(topLevelTypes: [], freeTestFunctions: ["checks"], declaresTests: true)
        #expect(LineScanner.imports(in: parsed) == ["Core"])
        #expect(LineScanner.testDeclarations(in: parsed) == declarations)
    }

    @Test func aFileIsAHelperWithoutTestsOrWithHelpersBesideThem() {
        let tests = LineScanner.scan("test checks\n")
        let helpers = LineScanner.scan("helper makeCore\n")
        let both = LineScanner.scan("test checks\nhelper makeCore\n")
        #expect(!tests.isHelper)
        #expect(helpers.isHelper)
        #expect(both.isHelper)
    }

    @Test func scanFileAtReadsAFile() throws {
        let directory = try TemporaryDirectory()
        defer {
            directory.remove()
        }
        let path = try directory.write("uses Core\ntest checks\n", to: "Checks.swift")
        let expected = SourceFacts(imports: ["Core"], topLevelTypes: [], freeTestFunctions: ["checks"], declaresTests: true)
        #expect(LineScanner.scan(fileAt: path) == expected)
    }

    @Test func scanFileAtGivesNilForAMissingFile() throws {
        let directory = try TemporaryDirectory()
        defer {
            directory.remove()
        }
        #expect(LineScanner.scan(fileAt: directory.path(of: "Missing.swift")) == nil)
    }
}
