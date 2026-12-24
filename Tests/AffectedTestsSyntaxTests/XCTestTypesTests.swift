import AffectedTestsCore
import Testing

/// Which classes and extensions are XCTest test cases, and what that makes
/// of their `test…()` methods, for every scanner (row 71).
@Suite struct XCTestTypesTests {
    /// A class that inherits a test case of the same file is one, as the
    /// usual base class shows, with no name in the map.
    @Test(arguments: Scanner.allCases)
    func aBaseClassInTheSameFileMakesATestCase(scanner: Scanner) {
        let facts = scanner.scan("""
            class BaseCase: XCTestCase {}
            final class OutputTests: BaseCase { func testOutput() {} }
            """)
        #expect(facts.declaresTests)
        #expect(!facts.isHelper)
        #expect(facts.testCounts == ["OutputTests": 1])
        #expect(facts.xcTestTypes == [
            XCTestType(name: "BaseCase", superclass: "XCTestCase", testMethods: 0, isTestCase: true),
            XCTestType(name: "OutputTests", superclass: "BaseCase", testMethods: 1, isTestCase: true),
        ])
    }

    /// A base class the file doesn't show leaves the class a helper's,
    /// which runs its whole target, until the map names the base or the
    /// class.
    @Test(arguments: Scanner.allCases)
    func aBaseClassFromAnotherFileNeedsTheMap(scanner: Scanner) {
        let source = "final class OutputTests: BaseCase { func testOutput() {} }"
        let unnamed = scanner.scan(source)
        #expect(!unnamed.declaresTests)
        #expect(unnamed.isHelper)
        #expect(unnamed.testCount == 0)
        #expect(unnamed.xcTestTypes == [XCTestType(name: "OutputTests", superclass: "BaseCase", testMethods: 1, isTestCase: false)])
        for names in [["BaseCase"], ["*Tests"]] {
            let named = scanner.scan(source, xcTestCases: XCTestCases(names))
            #expect(named.declaresTests, "\(names)")
            #expect(!named.isHelper, "\(names)")
            #expect(named.testCounts == ["OutputTests": 1], "\(names)")
        }
    }

    @Test(arguments: Scanner.allCases)
    func anExtensionInAFileOfItsOwnNeedsTheMap(scanner: Scanner) {
        let source = "extension OutputTests { func testMore() {} }"
        #expect(scanner.scan(source).isHelper)
        let named = scanner.scan(source, xcTestCases: XCTestCases(["*Tests"]))
        #expect(!named.isHelper)
        #expect(named.testCounts == ["OutputTests": 1])
        #expect(named.xcTestTypes == [XCTestType(name: "OutputTests", superclass: nil, testMethods: 1, isTestCase: true)])
    }

    /// What the map names doesn't make a helper's `test…()` a test: a
    /// class that inherits nothing is no test case, and an extension of a
    /// type no pattern matches extends none.
    @Test(arguments: Scanner.allCases)
    func aHelperStaysAHelperWhatTheMapNames(scanner: Scanner) {
        let cases = XCTestCases(["*Tests", "Server"])
        let sources = [
            "class Server { func testConnection() {} }",
            "extension Fixture { func testData() -> Int { 0 } }",
            "extension XCTestCase { func testHelper() {} }",
            "class OutputTests: XCTestCase { class func testShared() {} }",
        ]
        for source in sources {
            #expect(scanner.scan(source, xcTestCases: cases).testCount == 0, "\(source)")
        }
        #expect(scanner.scan("class Server { func testConnection() {} }", xcTestCases: cases).xcTestTypes.isEmpty)
        #expect(scanner.scan("extension XCTestCase { func testHelper() {} }").xcTestTypes.isEmpty)
    }

    /// A class's own generic parameters, a qualified base, generic
    /// arguments and protocols after it leave the first type it inherits.
    @Test(arguments: Scanner.allCases)
    func theSuperclassIsTheFirstTypeAClassInherits(scanner: Scanner) {
        let sources = [
            "class A<T>: Kit.BaseCase<T>, Sendable { func testX() {} }",
            "class A<T: Equatable, U: Sequence<T>>: BaseCase where T: Hashable { func testX() {} }",
            "final class A: BaseCase, @unchecked Sendable { func testX() {} }",
        ]
        for source in sources {
            let facts = scanner.scan(source, xcTestCases: XCTestCases(["BaseCase"]))
            #expect(facts.xcTestTypes.map(\.superclass) == ["BaseCase"], "\(source)")
            #expect(facts.testCounts == ["A": 1], "\(source)")
        }
    }

    /// A class and its extensions in the file make one type, whose methods
    /// add up.
    @Test(arguments: Scanner.allCases)
    func aClassAndItsExtensionsAreOneType(scanner: Scanner) {
        let facts = scanner.scan("""
            class OutputTests: BaseCase { func testA() {} }
            extension OutputTests { func testB() {} }
            extension OutputTests { func helper() {} }
            """)
        #expect(facts.xcTestTypes == [XCTestType(name: "OutputTests", superclass: "BaseCase", testMethods: 2, isTestCase: false)])
    }

    /// A class declared twice, as in the two branches of an `#if`, takes
    /// the first superclass.
    @Test(arguments: Scanner.allCases)
    func aClassDeclaredTwiceTakesItsFirstSuperclass(scanner: Scanner) {
        let facts = scanner.scan("class A: XCTestCase { func testA() {} }\nclass A: Base { func testB() {} }")
        #expect(facts.declaresTests)
        #expect(facts.xcTestTypes == [XCTestType(name: "A", superclass: "XCTestCase", testMethods: 2, isTestCase: true)])
    }

    @Test(arguments: Scanner.allCases)
    func classesThatInheritEachOtherAreNoTestCases(scanner: Scanner) {
        let facts = scanner.scan("class A: B { func testA() {} }\nclass B: A { func testB() {} }")
        #expect(!facts.declaresTests)
        #expect(facts.xcTestTypes.map(\.isTestCase) == [false, false])
    }
}
