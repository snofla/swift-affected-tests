import AffectedTestsCore
import AffectedTestsSyntax
import TestSupport
import Testing

/// What every scanner finds, checked for each of them.
@Suite struct ScannersTests {
    @Test(arguments: Scanner.allCases)
    func findsImportsIncludingAttributesAndAccessModifiers(scanner: Scanner) {
        let facts = scanner.scan("""
        import Testing
        @testable import Core
        @_spi(Internal) @testable import Feature
        public import Networking
        import struct Models.User
        @preconcurrency import Dispatch
        // import Commented
        let s = "import InString"
        """)
        #expect(facts.imports == ["Testing", "Core", "Feature", "Networking", "Models", "Dispatch"])
    }

    /// A type whose name is an escaped keyword is a type of that name, with
    /// its members and what it inherits (row 95).
    @Test(arguments: Scanner.allCases)
    func findsATypeNamedByAnEscapedKeyword(scanner: Scanner) {
        let facts = scanner.scan("""
        import XCTest
        final class `class`: XCTestCase { func testX() {} }
        struct `struct`: `Protocol` { static func `default`() -> Self { Self() } }
        let made = `struct`.default()
        """)
        #expect(facts.topLevelTypes == ["class", "struct"])
        #expect(facts.tests == ["class/testX"])
        #expect(facts.typeHeaders.map(\.name) == ["class", "struct"])
        #expect(facts.typeHeaders.map(\.inherits) == [["XCTestCase"], ["Protocol"]])
        #expect(facts.declarations.map(\.names) == [["class"], ["struct"], ["made"]])
        #expect(facts.declarations.last?.uses.contains("struct") == true)
        #expect(facts.xcTestTypes.map(\.name) == ["class"])
    }

    @Test(arguments: Scanner.allCases)
    func findsTopLevelTypesAndFreeTests(scanner: Scanner) {
        let facts = scanner.scan("""
        import Testing
        @Suite("Adding") struct AddTests {
            struct Nested { @Test func inner() {} }
            @Test func adds() {}
        }
        extension AddTests { @Test func more() {} }
        extension Outer.Inner {}
        final class LegacyTests: XCTestCase { func testX() {} }
        @Test("free", arguments: [1, 2]) func freeTest(x: Int) {}
        func helper() {}
        @MainActor @Test func onMain() {}
        """)
        #expect(facts.topLevelTypes == ["AddTests", "Outer", "LegacyTests"])
        #expect(facts.freeTestFunctions == ["freeTest", "onMain"])
        #expect(facts.declaresTests)
    }

    /// `#filePath` and `#file` are found where a test may read a file
    /// through them, once each and in order; not where they only pass a
    /// source location on, nor in a comment or a string (row 83).
    @Test(arguments: Scanner.allCases)
    func findsTheMacrosThatGiveTheFilesPath(scanner: Scanner) {
        let facts = scanner.scan("""
        import Testing
        // #filePath in a comment
        let note = "#file in a string"
        func check(_ value: Int, file: StaticString = #filePath, line: UInt = #line) {}
        func record(
            _ message: String,
            filePath: String = #filePath
        ) {
            XCTFail(message, file: #file, line: #line)
            Issue.record("x", sourceLocation: SourceLocation(fileID: #fileID, filePath: #filePath, line: #line, column: #column))
        }
        enum Place { case here(file: String = #file) }
        @Test func readsBesideItself() throws {
            let url = URL(fileURLWithPath: #filePath)
            let again = URL(fileURLWithPath: #filePath)
            let old = [#file]
        }
        """)
        #expect(facts.pathMacros == ["#filePath", "#file"])
        #expect(scanner.scan("let id = #fileID\n@Test func free() {}\n").pathMacros.isEmpty)
        #expect(scanner.scan("let path = \"\\(#file)\"\n").pathMacros == ["#file"])
    }

    /// `#filePath` as the argument `filePath:` of a call that makes a URL
    /// counts, since the test reads beside itself; in any other call it
    /// passes a source location on (row 90).
    @Test(arguments: Scanner.allCases)
    func aURLMadeFromTheFilesPathCounts(scanner: Scanner) {
        let counted = [
            "let url = URL(filePath: #filePath)",
            "let url = URL.init(filePath: #filePath).deletingLastPathComponent()",
            "let url: URL = .init(filePath: #filePath)",
            "let url = Foundation.URL(filePath: #file, directoryHint: .notDirectory)",
            "let url = Foundation.URL.init(filePath: #filePath)",
        ]
        for line in counted {
            #expect(scanner.scan(line + "\n").pathMacros.count == 1, "\(line)")
        }
        let passedOn = [
            "check(filePath: #filePath)",
            "let path = FilePath.init(filePath: #filePath)",
            "let url = URL(fileURLWithPath: \"x\", file: #file)",
            "let url = URL(filePath: x, more: f(filePath: #filePath))",
            "f(URL.self, filePath: #filePath)",
            "let url = make()(filePath: #filePath)",
        ]
        for line in passedOn {
            #expect(scanner.scan(line + "\n").pathMacros.isEmpty, "\(line)")
        }
    }

    /// Each top-level declaration other files can reach by a name gives its
    /// names, its own path macros and the names it uses: an extension its
    /// members', and its type's when it declares an initializer (row 91).
    @Test(arguments: Scanner.allCases)
    func findsTheDeclarationsANameReaches(scanner: Scanner) {
        let facts = scanner.scan("""
        import Foundation
        infix operator <~>
        public enum Files {
            public static let data = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        }
        extension Bundle {
            static var fixtures: URL { Files.data }
            #if DEBUG
            class var debugFixtures: URL { Files.data }
            #endif
            init(fixture: String) { self.init(path: fixture)! }
        }
        extension String { func trimmed() -> String { self } }
        func check(file: StaticString = #filePath) {}
        let (left, right) = (1, 2)
        let _ = #file
        typealias Path = String
        func <~> (a: Int, b: Int) -> Int { a }
        """)
        let declarations = facts.declarations
        #expect(declarations.map(\.names) == [
            [], ["Files"], ["fixtures", "debugFixtures", "Bundle"], ["trimmed"], ["check"], ["left", "right"], ["Path"], [],
        ])
        #expect(declarations.map(\.pathMacros) == [[], ["#filePath"], [], [], [], [], [], []])
        #expect(declarations[2].uses.isSuperset(of: ["Files", "data", "fixtures", "URL"]))
        #expect(!declarations[3].uses.contains("Files"))
    }

    /// What other code can use without naming it: an operator, an operator
    /// function, a precedence group, and in an extension a subscript,
    /// `callAsFunction` and an override; and the type each extension
    /// extends (row 64).
    @Test(arguments: Scanner.allCases)
    func findsWhatCodeCanUseWithoutAName(scanner: Scanner) {
        let facts = scanner.scan("""
        import Foundation
        infix operator <*>: Grouping
        precedencegroup Grouping { associativity: left }
        func <*> (a: Int, b: Int) -> Int { a }
        func == <T>(a: Box<T>, b: Box<T>) -> Bool { true }
        prefix func √(x: Double) -> Double { x }
        extension Picture {
            subscript(index: Int) -> Int { index }
            func callAsFunction() {}
            override func setUp() {}
            #if DEBUG
            override var name: String { "" }
            #endif
            static func == (a: Picture, b: Picture) -> Bool { true }
            func render(override: Bool) { let subscript = 1 }
            static let sample = Picture()
            subscript<T>(key: T) -> Int { 0 }
            override subscript(index: Int) -> Int { index }
            override class func < (a: Picture, b: Picture) -> Bool { true }
            override typealias Unit = Int
            override public init() {}
        }
        extension Foo.Bar { func baz() {} }
        extension [String: Int] { var total: Int { 0 } }
        extension [Int] { var sum: Int { 0 } }
        struct Plain { subscript(i: Int) -> Int { i } }
        """)
        let declarations = facts.declarations
        #expect(declarations.map(\.names) == [
            [], [], [], [], [], ["callAsFunction", "setUp", "name", "render", "sample", "Unit", "Picture"], ["baz"], ["total"], ["sum"], ["Plain"],
        ])
        #expect(declarations.map(\.unnamedUses) == [
            [.operator("<*>")],
            [.precedenceGroup("Grouping")],
            [.operator("<*>")],
            [.operator("==")],
            [.operator("√")],
            [
                .subscript, .callAsFunction, .override("setUp"), .override("name"), .operator("=="),
                .override("subscript"), .override("<"), .operator("<"), .override(""), .override("init"),
            ],
            [], [], [], [],
        ])
        #expect(declarations.map(\.extended) == [nil, nil, nil, nil, nil, "Picture", "Bar", "Dictionary", "Array", nil])
    }

    /// Every type a file declares, at any depth, and every extension, with
    /// the last component of each type its inheritance clause names (row
    /// 64).
    @Test(arguments: Scanner.allCases)
    func findsTheTypesAndWhatTheyInherit(scanner: Scanner) {
        let facts = scanner.scan("""
        import XCTest
        struct Picture: Equatable, @unchecked Sendable {}
        final class Base: XCTestCase, CustomStringConvertible {
            class var shared: Base { Base() }
            var description: String { "" }
        }
        class Plain {}
        struct Unique: ~Copyable {}
        enum Kind: String { case a }
        protocol Shape<Unit>: Swift.Equatable {}
        actor Store<Item: Hashable>: Sendable {}
        final class Box<T>: Base<T>, P where T: Q {}
        extension Picture: CustomStringConvertible & Hashable {}
        extension Foo.Bar where Baz: Equatable {}
        extension [String: Int]: Codable {}
        func make() { struct Local: Error {} }
        enum Outer { struct Inner: Codable {} }
        let actor = 1
        protocol Legacy: class {}
        struct Broken<T
        """)
        #expect(facts.typeHeaders == [
            TypeHeader(kind: .type, name: "Picture", inherits: ["Equatable", "Sendable"]),
            TypeHeader(kind: .class, name: "Base", inherits: ["XCTestCase", "CustomStringConvertible"]),
            TypeHeader(kind: .class, name: "Plain", inherits: []),
            TypeHeader(kind: .type, name: "Unique", inherits: []),
            TypeHeader(kind: .type, name: "Kind", inherits: ["String"]),
            TypeHeader(kind: .type, name: "Shape", inherits: ["Equatable"]),
            TypeHeader(kind: .type, name: "Store", inherits: ["Sendable"]),
            TypeHeader(kind: .class, name: "Box", inherits: ["Base", "P"]),
            TypeHeader(kind: .extension, name: "Picture", inherits: ["CustomStringConvertible", "Hashable"]),
            TypeHeader(kind: .extension, name: "Bar", inherits: []),
            TypeHeader(kind: .extension, name: "Dictionary", inherits: ["Codable"]),
            TypeHeader(kind: .type, name: "Local", inherits: ["Error"]),
            TypeHeader(kind: .type, name: "Outer", inherits: []),
            TypeHeader(kind: .type, name: "Inner", inherits: ["Codable"]),
            TypeHeader(kind: .type, name: "Legacy", inherits: []),
            TypeHeader(kind: .type, name: "Broken", inherits: []),
        ])
    }

    /// An override that the file ends in, as while it is typed, names no
    /// member yet.
    @Test(arguments: Scanner.allCases, ["extension Picture {\n    override", "extension Picture {\n    override var"])
    func readsAnOverrideThatTheFileEndsIn(scanner: Scanner, source: String) {
        let facts = scanner.scan(source)
        #expect(facts.declarations.map(\.unnamedUses) == [[.override("")]])
    }

    /// An extension of an array whose bracket the file never closes, as
    /// while it is typed.
    @Test(arguments: Scanner.allCases)
    func readsAnExtensionThatEndsInsideItsType(scanner: Scanner) {
        let facts = scanner.scan("extension [Int")
        #expect(facts.typeHeaders == [TypeHeader(kind: .extension, name: "Array", inherits: [])])
    }

    /// A suite nested in a type, and an extension of it by its dotted name,
    /// give only the top-level type, whose alternative in the filter runs
    /// their tests (rows 51 and 52).
    @Test(arguments: Scanner.allCases)
    func aNestedSuiteGivesOnlyItsTopLevelType(scanner: Scanner) {
        let facts = scanner.scan("""
        import Testing
        enum Outer {
            @Suite struct Inner { @Test func inner() {} }
        }
        extension Outer.Inner { @Test func extended() {} }
        """)
        #expect(facts.topLevelTypes == ["Outer"])
        #expect(facts.freeTestFunctions.isEmpty)
        #expect(facts.declaresTests)
    }

    @Test(arguments: Scanner.allCases)
    func ignoresBracesInStringsAndComments(scanner: Scanner) {
        let facts = scanner.scan(#"""
        /* { nested /* } */ { */
        let a = "}"
        let b = #"raw " } "#
        let c = """
            { multi } "
            """
        let d = "\(foo("}")) {"
        struct AfterStrings {}
        """#)
        #expect(facts.topLevelTypes == ["AfterStrings"])
    }

    @Test(arguments: Scanner.allCases)
    func anImportOfSomethingThatIsNotAModuleNameImportsNothing(scanner: Scanner) {
        let facts = scanner.scan("""
        import 42
        import
        import Core
        """)
        #expect(facts.imports == ["Core"])
    }

    @Test(arguments: Scanner.allCases)
    func aLoneAtSignIsNoAttribute(scanner: Scanner) {
        let facts = scanner.scan("""
        @
        import Core
        """)
        #expect(facts.imports == ["Core"])
    }

    @Test(arguments: Scanner.allCases)
    func aLineCommentAtTheEndOfTheFileIsStripped(scanner: Scanner) {
        let facts = scanner.scan("import Core\n// import Hidden")
        #expect(facts.imports == ["Core"])
    }

    @Test(arguments: Scanner.allCases)
    func backticksAroundANameAreDropped(scanner: Scanner) {
        let facts = scanner.scan("""
        import `Core`
        struct `Default` {}
        @Test func `free`() {}
        """)
        #expect(facts.imports == ["Core"])
        #expect(facts.topLevelTypes == ["Default"])
        #expect(facts.freeTestFunctions == ["free"])
    }

    @Test(arguments: Scanner.allCases)
    func twoTypeKeywordsInARowNameNoType(scanner: Scanner) {
        let facts = scanner.scan("""
        class struct Pair {}
        """)
        #expect(facts.topLevelTypes == ["Pair"])
    }

    @Test(arguments: Scanner.allCases)
    func aTypeKeywordAtTheEndNamesNoType(scanner: Scanner) {
        let facts = scanner.scan("struct")
        #expect(facts.topLevelTypes.isEmpty)
    }

    @Test(arguments: Scanner.allCases)
    func anEscapedQuoteDoesNotEndAString(scanner: Scanner) {
        let facts = scanner.scan(#"""
        let a = "quote \" { brace"
        struct After {}
        """#)
        #expect(facts.topLevelTypes == ["After"])
    }

    @Test(arguments: Scanner.allCases)
    func aStringLeftOpenEndsWithItsLine(scanner: Scanner) {
        let facts = scanner.scan("""
        let a = "open {
        struct After {}
        """)
        #expect(facts.topLevelTypes == ["After"])
    }

    @Test(arguments: Scanner.allCases)
    func helperFileIsNotATestFile(scanner: Scanner) {
        let facts = scanner.scan("""
        import Core
        extension User { static let fixture = User() }
        """)
        #expect(!facts.declaresTests)
        #expect(facts.topLevelTypes == ["User"])
    }

    @Test(arguments: Scanner.allCases)
    func scanFileAtReadsASwiftFile(scanner: Scanner) throws {
        let directory = try TemporaryDirectory()
        defer {
            directory.remove()
        }
        let source = "import Core\n@Test func checks() {}\n"
        let path = try directory.write(source, to: "Checks.swift")
        let facts = scanner.scan(fileAt: path)
        #expect(facts == scanner.scan(source))
        #expect(facts?.imports == ["Core"])
        #expect(facts?.freeTestFunctions == ["checks"])
    }

    // MARK: Where the token scanner once differed (row 27)

    @Test(arguments: Scanner.allCases)
    func aBraceInARegexLiteralHidesNothing(scanner: Scanner) {
        let facts = scanner.scan("""
        let pattern = /{/
        let quote = /"/
        let extended = #/ { " /#
        let lines = #/
          {
          /#
        struct After {}
        """)
        #expect(facts.topLevelTypes == ["After"])
    }

    @Test(arguments: Scanner.allCases)
    func aSlashAfterAnOperandDivides(scanner: Scanner) {
        let facts = scanner.scan("""
        let half = total / 2; struct Inside { let third = total / 3 }
        let quarter = (total) / 4; struct After {}
        """)
        #expect(facts.topLevelTypes == ["Inside", "After"])
    }

    @Test(arguments: Scanner.allCases)
    func aKeywordAsAMemberNameIsNoType(scanner: Scanner) {
        let facts = scanner.scan("""
        let kind = Kind.class
        let count = 1
        """)
        #expect(facts.topLevelTypes.isEmpty)
    }

    @Test(arguments: Scanner.allCases)
    func aQualifiedTestAttributeMarksATest(scanner: Scanner) {
        let facts = scanner.scan("""
        @Testing.Test func qualified() {}
        @Testing.Suite struct Checks {}
        """)
        #expect(facts.freeTestFunctions == ["qualified"])
        #expect(facts.topLevelTypes == ["Checks"])
        #expect(facts.declaresTests)
    }

    @Test(arguments: Scanner.allCases)
    func aSuperclassOrExtensionXCTestCaseDeclaresTests(scanner: Scanner) {
        let sources = [
            "final class LegacyTests: XCTestCase {}",
            "class LegacyTests: XCTest.XCTestCase {}",
            "class LegacyTests<Value>: Base, XCTestCase where Value: Equatable {}",
            "extension XCTestCase {}",
        ]
        for source in sources {
            #expect(scanner.scan(source).declaresTests, "\(source)")
        }
    }

    /// A method XCTest runs: `test…()`, with no parameters, neither
    /// `static` nor `class`, in a test case or an extension of one (rows 70
    /// and 71).
    @Test(arguments: Scanner.allCases)
    func aMethodXCTestRunsDeclaresATest(scanner: Scanner) {
        let sources = [
            "class Checks: XCTestCase { func testIt() {} }",
            "class Checks: XCTestCase {}\nextension Checks { func testMore() {} }",
            "final class Checks: XCTestCase { @MainActor override func testIt() async throws {} }",
            "class Checks: XCTestCase { public final func testIt() {} }",
            "class Checks: XCTestCase {\n#if DEBUG\nfunc testDebug() {}\n#endif\n}",
        ]
        for source in sources {
            let facts = scanner.scan(source)
            #expect(facts.declaresTests, "\(source)")
            #expect(!facts.isHelper, "\(source)")
        }
    }

    /// A Swift Testing test is marked `@Test`, whatever its name: a `test…`
    /// with parameters, `static`, free, or in a struct is a test all the
    /// same, and counts once (row 70).
    @Test(arguments: Scanner.allCases)
    func aTestMarkedTestIsATestWhateverItsName(scanner: Scanner) {
        let facts = scanner.scan("""
            import Testing
            struct AddTests {
                @Test func testAdds() {}
                @Test(arguments: [1, 2]) func testAddsMany(x: Int) {}
                @Test static func testStatic() {}
            }
            enum Namespace { @Test func testInEnum() {} }
            @Test func testFree() {}
            """)
        #expect(facts.declaresTests)
        #expect(!facts.isHelper)
        #expect(facts.topLevelTypes == ["AddTests", "Namespace"])
        #expect(facts.freeTestFunctions == ["testFree"])
        #expect(facts.testCounts == ["AddTests": 3, "Namespace": 1])
        #expect(facts.testCount == 5)
    }

    /// `@Test` on a line of its own, its arguments over several lines, or
    /// beside other attributes, marks the function after it, as an
    /// `override` on a line of its own leaves an XCTest method one.
    @Test(arguments: Scanner.allCases)
    func aTestAttributeOnItsOwnLineMarksTheFunctionAfterIt(scanner: Scanner) {
        let facts = scanner.scan("""
            import Testing
            struct LayoutTests {
                @Test
                func testOnItsOwnLine() {}

                @Test(
                    "named over lines",
                    arguments: [1, 2]
                )
                func testArguments(x: Int) {}

                @Test
                @MainActor
                func testBeforeAnotherAttribute() async {}

                @MainActor
                @Test("after another attribute")
                static func testAfterAnotherAttribute() {}

                @available(macOS 13, *)
                @Test func testAvailable() {}
            }

            @Test
            func freeOnItsOwnLine() {}

            @Test(
                arguments: ["a"]
            )
            func freeWithArguments(value: String) {}

            final class LegacyTests: XCTestCase {
                override
                func testSplit() {}
            }
            """)
        #expect(facts.declaresTests)
        #expect(!facts.isHelper)
        #expect(facts.topLevelTypes == ["LayoutTests", "LegacyTests"])
        #expect(facts.freeTestFunctions == ["freeOnItsOwnLine", "freeWithArguments"])
        #expect(facts.testCounts == ["LayoutTests": 5, "LegacyTests": 1])
        #expect(facts.testCount == 8)
    }

    /// A function named `test…` that XCTest doesn't run is a helper's, such
    /// as `LineScanner.testDeclarations(in:)`, whose file a change ran no
    /// tests for (row 70).
    @Test(arguments: Scanner.allCases)
    func aFunctionNamedTestThatXCTestDoesNotRunDeclaresNoTest(scanner: Scanner) {
        let sources = [
            "struct LineScanner { static func testDeclarations(in source: String) -> Int { 0 } }",
            "struct Fixture { func testData() -> Int { 0 } }",
            "enum Fixtures { static func testURL() -> String { \"\" } }",
            "actor Server { func testConnection() {} }",
            "protocol Checking { func testShape() }",
            "class Base { static func testSetUp() {} }",
            "class Base { class func testSetUp() {} }",
            "final class Server { func testConnection(timeout: Int) {} }",
            "func testLoose() {}",
            "func outer() { func testLocal() {} }",
        ]
        for source in sources {
            let facts = scanner.scan(source)
            #expect(!facts.declaresTests, "\(source)")
            #expect(facts.isHelper, "\(source)")
            #expect(facts.testCount == 0, "\(source)")
        }
    }

    @Test(arguments: Scanner.allCases)
    func anXCTestCaseThatIsNoSuperclassDeclaresNoTests(scanner: Scanner) {
        let sources = [
            "let XCTestCase = 1",
            "func run(_ test: XCTestCase) {}",
            "extension Helper where Self: XCTestCase {}",
            "typealias Base = XCTestCase",
        ]
        for source in sources {
            #expect(!scanner.scan(source).declaresTests, "\(source)")
        }
    }
}


/// The scanners the expectations are checked for.
enum Scanner: String, CaseIterable, Sendable {
    case token
    case syntax

    /// The facts of `source`, as the scanner finds them.
    func scan(_ source: String) -> SourceFacts {
        switch self {
        case .token:
            TokenScanner.scan(source)
        case .syntax:
            SyntaxScanner.scan(source)
        }
    }

    /// The facts of `source`, where `xcTestCases` names XCTest test cases.
    func scan(_ source: String, xcTestCases: XCTestCases) -> SourceFacts {
        switch self {
        case .token:
            TokenScanner.scan(source, xcTestCases: xcTestCases)
        case .syntax:
            SyntaxScanner.scan(source, xcTestCases: xcTestCases)
        }
    }

    /// The facts of the file at `path`, as the scanner finds them.
    func scan(fileAt path: String) -> SourceFacts? {
        switch self {
        case .token:
            TokenScanner.scan(fileAt: path)
        case .syntax:
            SyntaxScanner.scan(fileAt: path)
        }
    }
}
