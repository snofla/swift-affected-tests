@testable import AffectedTestsCore
import Testing

@Suite struct TokenScannerTests {
    @Test func aTokenScannerIsAValueOfItsType() {
        let scanner = TokenScanner()
        let facts = type(of: scanner).scan("import Core\n@Test func checks() {}\n")
        #expect(facts.imports == ["Core"])
        #expect(facts.freeTestFunctions == ["checks"])
    }

    @Test func parseBlanksCommentsAndStringsAndKeepsTheLines() {
        let parsed = TokenScanner.parse("""
        import Core // and more
        let s = "a { b"

        struct S {}
        """)
        #expect(parsed.lines == [["import", "Core"], ["let", "s", "="], [], ["struct", "S", "{", "}"]])
    }

    @Test func importsAndTestDeclarationsReadOneParse() {
        let parsed = TokenScanner.parse("""
        import Testing
        @testable import Core
        @Suite struct CoreTests {}
        @Test func free() {}
        """)
        let declarations = TestDeclarations(topLevelTypes: ["CoreTests"], freeTestFunctions: ["free"], declaresTests: true)
        #expect(TokenScanner.imports(in: parsed) == ["Testing", "Core"])
        #expect(TokenScanner.testDeclarations(in: parsed) == declarations)
    }

    @Test func anAtSignAtTheEndNamesNoAttribute() {
        let facts = TokenScanner.scan("struct Value {}\n@")
        #expect(facts.topLevelTypes == ["Value"])
        #expect(!facts.declaresTests)
    }

    @Test func aTestInBracesBeforeAnyDeclarationBelongsToNone() {
        let tokens = TokenScanner.tokenize("{ @Test func a() {} } func helper() {}")
        let file = TokenScanner.XCTestFile(tokens: tokens, xcTestCases: .none)
        let declarations = TokenScanner.topLevelDeclarations(inTokens: tokens, file: file)
        let helper = TokenScanner.TopLevelDeclaration(keyword: "func", name: "helper", isPrivate: false, holdsTests: false)
        #expect(declarations == [helper])
    }

    @Test func xCTestCaseWithNothingBeforeItIsNoSuperclass() {
        let facts = TokenScanner.scan("XCTestCase")
        #expect(!facts.declaresTests)
    }
}
