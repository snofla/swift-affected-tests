import AffectedTestsCore
import Testing

/// Which test files declare helpers beside their tests, which other files'
/// tests may call, for every scanner (row 60).
@Suite struct HelperDeclarationsTests {
    @Test(arguments: Scanner.allCases)
    func aTopLevelDeclarationBesideTestsIsAHelper(scanner: Scanner) {
        let sources = [
            "@Suite struct T { @Test func a() {} }\nfunc makeBoard() -> Int { 1 }",
            "@Test func a() {}\nlet sample = 1",
            "@Test func a() {}\nstruct Fixture {}",
            "@Test func a() {}\nextension Board { static let sample = Board() }",
            "@Test func a() {}\npublic protocol Providing {}",
            "@Test func a() {}\ntypealias Pair = (Int, Int)",
            "@Test func a() {}\nprivate(set) var count = 0",
            "@Test func a() {}\n#if DEBUG\nfunc debugOnly() {}\n#endif",
            "@Test func a() {}\nprefix operator ***",
            "final class LegacyTests: XCTestCase { func testX() {} }\nextension XCTestCase { func assertBoard() {} }",
        ]
        for source in sources {
            let facts = scanner.scan(source)
            #expect(facts.declaresTests, "\(source)")
            #expect(facts.declaresHelpers, "\(source)")
            #expect(facts.isHelper, "\(source)")
        }
    }

    /// A helper's name and its uses are spelled alike, with backticks only
    /// where a name needs them, so that a use in backticks finds the
    /// declaration (row 34).
    @Test(arguments: Scanner.allCases)
    func aBacktickedNameIsSpelledAsItsDeclaration(scanner: Scanner) throws {
        let facts = scanner.scan("""
            @Test func a() {}
            func `make board`() -> Int { `Helper`.make() + `Output checks`.make() }
            """)
        let declaration = try #require(facts.declarations.first { $0.names == ["`make board`"] })
        #expect(declaration.uses.isSuperset(of: ["Helper", "`Output checks`"]))
        #expect(!declaration.uses.contains("`Helper`"))
    }

    @Test(arguments: Scanner.allCases)
    func testsImportsAndWhatStaysInTheFileAreNoHelpers(scanner: Scanner) {
        let sources = [
            "import Testing\n@testable import Core\nimport struct Models.User\n@Test func a() {}",
            "@Suite struct T { @Test func a() {} func helper() {} struct Nested {} }",
            "@Test func a() {}\nprivate func helper() {}",
            "@Test func a() {}\nfileprivate let sample = 1",
            "@Test func a() {}\nprivate struct Fixture {}",
            "@Test func a() {}\nprivate extension Board { static let sample = Board() }",
            "struct AddTests { @Test func a() {} }\nextension AddTests { func helper() {} }",
            "class LegacyTests: XCTestCase { func testX() {} }",
            "extension AddTests { @Test func more() {} }",
            "@Test func a() {}\n#warning(\"later\")",
        ]
        for source in sources {
            let facts = scanner.scan(source)
            #expect(facts.declaresTests, "\(source)")
            #expect(!facts.declaresHelpers, "\(source)")
            #expect(!facts.isHelper, "\(source)")
        }
    }

    @Test(arguments: Scanner.allCases)
    func aFileWithoutTestsIsAHelperWhateverItDeclares(scanner: Scanner) {
        let facts = scanner.scan("private func helper() {}")
        #expect(!facts.declaresTests)
        #expect(!facts.declaresHelpers)
        #expect(facts.isHelper)
    }
}
