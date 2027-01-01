@testable import AffectedTestsCore
import Testing

@Suite struct TokenScannerTests {
    @Test func aTokenScannerIsAValueOfItsType() {
        let scanner = TokenScanner()
        let facts = type(of: scanner).scan("import Core\n@Test func checks() {}\n")
        #expect(facts.imports == ["Core"])
        #expect(facts.freeTestFunctions == ["checks"])
    }

    /// A backticked name is one token, with its backticks where it needs
    /// them (row 34) or where the scanner reads the word as a keyword (row
    /// 95), and one that no backtick closes on its line is read as if it had
    /// none.
    @Test func aBacktickedNameIsOneToken() {
        #expect(TokenScanner.tokenize("x.`adds two`(`default`, `café`)") == ["x", ".", "`adds two`", "(", "`default`", ",", "café", ")"])
        #expect(TokenScanner.spelledName("`default`") == "default")
        #expect(TokenScanner.spelledName("`adds two`") == "`adds two`")
        #expect(TokenScanner.spelledName("café") == "café")
        #expect(TokenScanner.tokenize("a `b c\nd") == ["a", "b", "c", "d"])
        #expect(TokenScanner.tokenize("a `b c") == ["a", "b", "c"])
    }

    /// A test whose parameter clause never closes, as in a file cut short,
    /// is named with no labels: the token scanner can't tell them (row 66).
    @Test func aTestWhoseParametersNeverCloseIsNamedWithoutLabels() {
        #expect(TokenScanner.scan("import Testing\n@Test func cut(value: Int").tests == ["cut()"])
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
        let declarations = TokenScanner.testDeclarations(in: parsed)
        #expect(TokenScanner.imports(in: parsed) == ["Testing", "Core"])
        #expect(declarations.topLevelTypes == ["CoreTests"])
        #expect(declarations.freeTestFunctions == ["free"])
        #expect(declarations.declaresTests)
        #expect(declarations.declarations.map(\.names) == [["CoreTests"], ["free"]])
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
