import AffectedTestsCore
import Testing

/// How many tests each top-level type of a file declares, for every
/// scanner (row 63).
@Suite struct TestCountsTests {
    @Test(arguments: Scanner.allCases)
    func countsTheTestsOfEachTopLevelTypeAndItsNestedTypes(scanner: Scanner) {
        let facts = scanner.scan("""
            @Suite struct AddTests {
                struct Nested { @Test func inner() {} }
                @Test func adds() {}
                @Test(arguments: [1, 2]) func addsMany(x: Int) {}
                @Test func testNamed() {}
                func helper() {}
            }
            extension AddTests { @Test func more() {} }
            final class LegacyTests: XCTestCase {
                func testOld() {}
                func testWith(value: Int) {}
                #if DEBUG
                func testDebug() {}
                #endif
            }
            @Test func free() {}
            func outside() { func testLocal() {} }
            protocol Checking { func testShape() }
            struct Plain {
                func make() {}
                static func == (a: Plain, b: Plain) -> Bool { true }
            }
            """)
        #expect(facts.testCounts == ["AddTests": 5, "LegacyTests": 2])
        #expect(facts.freeTestFunctions == ["free"])
        #expect(facts.testCount == 8)
    }

    /// XCTest runs `test…()` in a test case only, and its extensions
    /// (rows 70 and 71).
    @Test(arguments: Scanner.allCases)
    func aMethodNamedTestCountsInATestCaseOrItsExtension(scanner: Scanner) {
        let facts = scanner.scan("""
            struct Plain { func testMake() {} }
            class Old: XCTestCase { func testIt() {} }
            extension Old { func testMore() {} }
            """)
        #expect(facts.declaresTests)
        #expect(facts.testCounts == ["Old": 2])
    }

    @Test(arguments: Scanner.allCases)
    func aFileWithoutTestsCountsNone(scanner: Scanner) {
        let facts = scanner.scan("struct Plain { func make() {} }\nfunc helper() {}")
        #expect(facts.testCounts.isEmpty)
        #expect(facts.testCount == 0)
    }
}
