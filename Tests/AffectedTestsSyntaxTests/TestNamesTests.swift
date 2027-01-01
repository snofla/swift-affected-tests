import AffectedTestsCore
import Testing

/// The tests a file declares, each as `swift test list` names it within its
/// module (row 66), for each scanner.
@Suite struct TestNamesTests {
    /// The names `swift test list` printed for these files, measured with
    /// Swift 6.2 in row 66, without the module's prefix.
    @Test(arguments: Scanner.allCases)
    func theNamesAreTheOnesSwiftTestLists(scanner: Scanner) {
        let swiftTesting = scanner.scan("""
            import Testing
            @Suite struct OutputTests {
                @Test func hardCase() {}
                @Test func hardCaseTwo() {}
                @Test(arguments: [1, 2]) func sized(value: Int) {}
                @Test(arguments: [3]) func unlabelled(_ value: Int) {}
                @Test("A display name") func named() {}
                @Suite struct Inner {
                    @Test func deep() {}
                }
            }
            extension OutputTests.Inner {
                @Test func extended() {}
            }
            @Test func freeCheck() {}
            struct Plain {
                @Test func inPlain() {}
            }
            actor Isolated {
                @Test func inActor() {}
            }
            """)
        #expect(swiftTesting.tests == [
            "OutputTests/hardCase()",
            "OutputTests/hardCaseTwo()",
            "OutputTests/sized(value:)",
            "OutputTests/unlabelled(_:)",
            "OutputTests/named()",
            "OutputTests/Inner/deep()",
            "OutputTests/Inner/extended()",
            "freeCheck()",
            "Plain/inPlain()",
            "Isolated/inActor()",
        ])
        let xcTest = scanner.scan("""
            import XCTest
            final class LegacyTests: XCTestCase {
                func testHard() {}
                func testHardTwo() {}
                func testWith(value: Int) {}
                static func testStatic() {}
                func helper() {}
            }
            """)
        #expect(xcTest.tests == ["LegacyTests/testHard", "LegacyTests/testHardTwo"])
    }

    /// A raw identifier keeps its backticks, and a name that needs none loses
    /// them, as `swift test list` printed them, measured with Swift 6.2 in
    /// row 34: `init`, `self` and `_` keep them as a test's name, but not as
    /// a suite's, and a `/` or a `.` inside backticks divides nothing. An
    /// escaped keyword, as `` `init` ``, is a name (row 95).
    @Test(arguments: Scanner.allCases)
    func rawIdentifiersAreNamedAsSwiftTestListsThem(scanner: Scanner) {
        let facts = scanner.scan("""
            import Testing
            @Test func `adds two numbers`() {}
            @Test func `1st`() {}
            @Test func `default`() {}
            @Test func `café`() {}
            @Test func `self`() {}
            @Suite struct `Output checks` {
                @Test func `hard case`() {}
                @Test(arguments: [1]) func `with label`(value: Int) {}
                @Test func `init`() {}
                @Test func `_`() {}
                @Test func `a/b`() {}
                @Test func `dots.in.name`() {}
                @Suite struct `Inner suite` {
                    @Test func `deep one`() {}
                }
            }
            extension `Output checks` {
                @Test func `in extension`() {}
            }
            @Suite struct `a-b` {
                @Test func a() {}
            }
            enum Outer {
                @Suite struct `self` {
                    @Test func a() {}
                }
            }
            """)
        let expected = [
            "`adds two numbers`()",
            "`1st`()",
            "default()",
            "café()",
            "`self`()",
            "`Output checks`/`hard case`()",
            "`Output checks`/`with label`(value:)",
            "`Output checks`/`init`()",
            "`Output checks`/`_`()",
            "`Output checks`/`a/b`()",
            "`Output checks`/`dots.in.name`()",
            "`Output checks`/`Inner suite`/`deep one`()",
            "`Output checks`/`in extension`()",
            "`a-b`/a()",
            "Outer/self/a()",
        ]
        #expect(facts.tests == expected)
        #expect(facts.freeTestFunctions == ["`adds two numbers`", "`1st`", "default", "café", "`self`"])
        #expect(facts.topLevelTypes.starts(with: ["`Output checks`", "`a-b`"]))
    }

    /// An escaped keyword names a suite and its tests, keeping its backticks
    /// only where `swift test list` printed them with Swift 6.2, on Linux
    /// and on macOS (rows 34 and 95).
    @Test(arguments: Scanner.allCases)
    func escapedKeywordsNameSuitesAndTests(scanner: Scanner) {
        let facts = scanner.scan("""
            import Testing
            @Suite struct `class` {
                @Test func `deinit`() {}
                @Test func `subscript`() {}
                @Test func `self`() {}
                @Test func `Self`() {}
                @Test func `Type`() {}
                @Test func `func`() {}
                @Test func `static`(`for` value: Int) {}
            }
            @Suite struct `init` {
                @Test func a() {}
            }
            extension `class` {
                @Test func `open`() {}
            }
            @Test func `default`() {}
            @Test func `where`() {}
            """)
        #expect(facts.tests == [
            "class/deinit()",
            "class/subscript()",
            "class/`self`()",
            "class/`Self`()",
            "class/Type()",
            "class/func()",
            "class/static(for:)",
            "init/a()",
            "class/open()",
            "default()",
            "where()",
        ])
        #expect(facts.topLevelTypes == ["class", "init"])
        #expect(facts.freeTestFunctions == ["default", "where"])
        #expect(facts.testCounts == ["class": 8, "init": 1])
    }

    /// A test function with no name, as in a file being written, names no
    /// test.
    @Test(arguments: Scanner.allCases)
    func aTestWithoutANameIsNoTest(scanner: Scanner) {
        let facts = scanner.scan("import Testing\n@Test func () {}\n@Suite struct S {\n@Test func () {}\n}\n")
        #expect(facts.freeTestFunctions.isEmpty)
        #expect(facts.tests.isEmpty)
        #expect(scanner.scan("import Testing\n@Test func open() {}\n").freeTestFunctions == ["open"])
    }

    /// Parameters whose types hold commas, generic clauses and closures still
    /// give one label each.
    @Test(arguments: Scanner.allCases)
    func eachParameterGivesItsLabel(scanner: Scanner) {
        let facts = scanner.scan("""
            import Testing
            struct Cases {
                @Test(arguments: [[1: "a"]], [(1, 2)])
                func pairs(of values: [Int: String], _ pair: (Int, Int)) {}
                @Test(arguments: [1])
                func generic<T: Equatable & Sendable>(value: T) {}
                @Test(.enabled(if: { true }()), arguments: [{ (a: Int, b: Int) -> Int in a + b }])
                func closure(_ operation: @Sendable (Int, Int) -> Int) {}
                @Test(arguments: [Dictionary<String, Int>()])
                func dictionary(of table: Dictionary<String, Int>) {}
            }
            """)
        #expect(facts.tests == [
            "Cases/pairs(of:_:)",
            "Cases/generic(value:)",
            "Cases/closure(_:)",
            "Cases/dictionary(of:)",
        ])
    }

    /// A function in a function's or a property's body, or in a protocol,
    /// is no test; nor is an operator, or a `class func`.
    @Test(arguments: Scanner.allCases)
    func aFunctionOutsideTypesBodiesIsNoTest(scanner: Scanner) {
        let facts = scanner.scan("""
            import Testing
            import XCTest
            struct Suite {
                func helper() {
                    @Test func local() {}
                }
                var value: Int {
                    func nested() -> Int { 1 }
                    return nested()
                }
                @Test func kept() {}
            }
            protocol Checks {
                func testInProtocol()
            }
            final class Cases: XCTestCase {
                class func testClassMethod() {}
                func testKept() {}
            }
            """)
        #expect(facts.tests == ["Suite/kept()", "Cases/testKept"])
    }

    /// An extension of a test case that the file doesn't declare runs its
    /// methods once `xcTestCases` names the class, as XCTest does.
    @Test(arguments: Scanner.allCases)
    func anExtensionOfANamedTestCaseNamesItsMethods(scanner: Scanner) {
        let source = """
            import XCTest
            extension LegacyTests {
                func testExtended() {}
            }
            """
        #expect(scanner.scan(source).tests.isEmpty)
        #expect(scanner.scan(source, xcTestCases: XCTestCases(["LegacyTests"])).tests == ["LegacyTests/testExtended"])
    }

    /// A test that the file leaves unfinished, with no parameter clause,
    /// is named with none, as the parser reads it.
    @Test(arguments: Scanner.allCases)
    func anUnfinishedTestIsNamedWithoutLabels(scanner: Scanner) {
        #expect(scanner.scan("import Testing\n@Test func unfinished").tests == ["unfinished()"])
    }

    /// A test in an extension of a type that is no path of names, such as
    /// `[A]`, can't be named, and is left out; a repeated name is kept once.
    @Test(arguments: Scanner.allCases)
    func aTestWithoutAPathIsLeftOut(scanner: Scanner) {
        let facts = scanner.scan("""
            import Testing
            extension [Int] {
                @Test func inArray() {}
            }
            #if os(Linux)
            @Test func twice() {}
            #else
            @Test func twice() {}
            #endif
            """)
        #expect(facts.tests == ["twice()"])
    }
}
