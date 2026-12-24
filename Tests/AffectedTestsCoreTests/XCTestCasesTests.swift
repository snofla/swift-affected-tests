@testable import AffectedTestsCore
import Testing

/// The rule that decides whether a class or an extension is an XCTest test
/// case (row 71).
@Suite struct XCTestCasesTests {
    @Test func aPatternMatchesANameWithStarAndQuestionMark() {
        let cases = XCTestCases(["BaseTestCase", "*Tests", "Case?"])
        #expect(cases.pattern(matching: "BaseTestCase") == "BaseTestCase")
        #expect(cases.pattern(matching: "OutputTests") == "*Tests")
        #expect(cases.pattern(matching: "CaseA") == "Case?")
        #expect(cases.pattern(matching: "CaseAB") == nil)
        #expect(XCTestCases.none.pattern(matching: "OutputTests") == nil)
    }

    @Test func aClassThatInheritsXCTestCaseOrATestCaseOfItsFileIsOne() {
        let classes = ["Base": "XCTestCase", "Middle": "Base", "Leaf": "Middle", "Other": "NSObject"]
        #expect(XCTestCases.none.testCases(among: classes) == ["Base", "Middle", "Leaf"])
    }

    @Test func aPatternNamesASuperclassOrTheClassItself() {
        let classes = ["OutputTests": "SnapshotCase", "Fixture": "NSObject", "Server": "Kit"]
        #expect(XCTestCases(["SnapshotCase"]).testCases(among: classes) == ["OutputTests"])
        #expect(XCTestCases(["*Tests"]).testCases(among: classes) == ["OutputTests"])
        #expect(XCTestCases(["Fix*"]).testCases(among: classes) == ["Fixture"])
    }

    @Test func classesThatInheritEachOtherAreNoTestCases() {
        #expect(XCTestCases.none.testCases(among: ["A": "B", "B": "A"]).isEmpty)
    }

    @Test func anExtensionIsOneOfATestCaseOfItsFileOrOfANameAPatternMatches() {
        let cases = XCTestCases(["*Tests"])
        #expect(cases.isTestCase(extending: "Base", given: ["Base"]))
        #expect(cases.isTestCase(extending: "OutputTests", given: []))
        #expect(!cases.isTestCase(extending: "Fixture", given: []))
    }

    /// The members of `extension XCTestCase` are helpers that every test
    /// case may call.
    @Test func anExtensionOfXCTestCaseIsNoTestCase() {
        #expect(!XCTestCases(["*"]).isTestCase(extending: "XCTestCase", given: []))
    }
}
