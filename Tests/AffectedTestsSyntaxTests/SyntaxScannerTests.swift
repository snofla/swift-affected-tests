@testable import AffectedTestsSyntax
import AffectedTestsCore
import Testing

@Suite struct SyntaxScannerTests {
    @Test func aSyntaxScannerIsAValueOfItsType() {
        let scanner = SyntaxScanner()
        let facts = type(of: scanner).scan("import Core\n@Test func checks() {}\n")
        #expect(facts.imports == ["Core"])
        #expect(facts.freeTestFunctions == ["checks"])
    }

    @Test func parseGivesTheWholeSyntaxTree() {
        let source = "import Core // and more\nstruct S {}\n"
        let parsed = SyntaxScanner.parse(source)
        #expect(parsed.statements.count == 2)
        #expect(parsed.description == source)
    }

    @Test func importsAndTestDeclarationsReadOneParse() {
        let parsed = SyntaxScanner.parse("""
        import Testing
        @testable import Core
        @Suite struct CoreTests {}
        @Test func free() {}
        """)
        let declarations = SyntaxScanner.testDeclarations(in: parsed)
        #expect(SyntaxScanner.imports(in: parsed) == ["Testing", "Core"])
        #expect(declarations.topLevelTypes == ["CoreTests"])
        #expect(declarations.freeTestFunctions == ["free"])
        #expect(declarations.declaresTests)
        #expect(declarations.declarations.map(\.names) == [["CoreTests"], ["free"]])
    }

    @Test func everyBranchOfAnIfBlockIsAtTheTopLevel() {
        let facts = SyntaxScanner.scan("""
        #if canImport(UIKit)
        import UIKit
        struct Touch {}
        #elseif os(macOS)
        import AppKit
        @Test func clicks() {}
        #elseif os(Linux)
        #else
        print("other")
        #endif
        """)
        #expect(facts.imports == ["UIKit", "AppKit"])
        #expect(facts.topLevelTypes == ["Touch"])
        #expect(facts.freeTestFunctions == ["clicks"])
    }

    @Test func everyKindOfTypeIsATopLevelType() {
        let facts = SyntaxScanner.scan("""
        struct Value {}
        class Reference {}
        enum Choice {}
        actor Worker {}
        extension Value {}
        """)
        #expect(facts.topLevelTypes == ["Value", "Reference", "Choice", "Worker"])
    }

    @Test(arguments: ["XCTestCase", "XCTest.XCTestCase"])
    func aClassThatInheritsFromXCTestCaseDeclaresTests(superclass: String) {
        let facts = SyntaxScanner.scan("final class LegacyTests: \(superclass) {}")
        #expect(facts.declaresTests)
        #expect(facts.topLevelTypes == ["LegacyTests"])
    }

    @Test func aClassThatInheritsFromAnotherTypeDeclaresNoTests() {
        let facts = SyntaxScanner.scan("final class Model: NSObject, Sendable {}")
        #expect(!facts.declaresTests)
    }

    @Test func aFunctionWithNoNameIsNoTest() {
        let facts = SyntaxScanner.scan("func () {}")
        #expect(!facts.declaresTests)
    }

    @Test func anExtensionOfXCTestCaseDeclaresTests() {
        let facts = SyntaxScanner.scan("extension XCTestCase { func helper() {} }")
        #expect(facts.declaresTests)
        #expect(facts.topLevelTypes == ["XCTestCase"])
    }

    @Test func aTypeThatStartsWithNoNameIsNoTopLevelType() {
        let facts = SyntaxScanner.scan("""
        extension [Int] {}
        extension Array<Int> {}
        extension Swift.Dictionary {}
        """)
        #expect(facts.topLevelTypes == ["Array", "Swift"])
        #expect(!facts.declaresTests)
    }

    @Test func otherDeclarationsAndStatementsAreNoTypesOrTests() {
        let facts = SyntaxScanner.scan("""
        protocol Checking {}
        typealias Count = Int
        let value = 1
        @MainActor func run() {}
        print(value)
        """)
        #expect(facts.topLevelTypes.isEmpty)
        #expect(facts.freeTestFunctions.isEmpty)
        #expect(!facts.declaresTests)
    }

    @Test func aTestAttributeInAnIfBlockMarksAFreeTest() {
        let facts = SyntaxScanner.scan("""
        #if DEBUG
        @Test
        #else
        @available(*, unavailable)
        #endif
        func maybe() {}
        #if DEBUG
        @MainActor
        #else
        #endif
        func helper() {}
        """)
        #expect(facts.freeTestFunctions == ["maybe"])
    }

    /// The syntax scanner places a method in the type that holds it, where
    /// the token scanner sees only the top-level type: a struct's `test…()`
    /// in a class, or a function in a closure's or an accessor's body, is
    /// no method XCTest runs (row 70).
    @Test func aMethodXCTestRunsIsInTheNearestType() {
        let helpers = [
            "class Outer { struct Fixture { func testData() {} } }",
            "class Outer { let make = { func testMade() {} } }",
            "class Outer { var value: Int { func testRead() {}\n return 1 } }",
            "class Outer { func helper() { func testLocal() {} } }",
        ]
        for source in helpers {
            #expect(!SyntaxScanner.scan(source).declaresTests, "\(source)")
        }
        #expect(!SyntaxScanner.scan("enum Namespace { class Plain { func testIt() {} } }").declaresTests)
        #expect(!SyntaxScanner.scan("extension [String] { func testIt() {} }", xcTestCases: XCTestCases(["*"])).declaresTests)
        let nested = SyntaxScanner.scan("enum Namespace { class Checks: XCTestCase { func testIt() {} } }")
        #expect(nested.declaresTests)
        #expect(nested.testCounts == ["Namespace": 1])
    }
}
