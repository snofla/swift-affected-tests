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

    @Test(arguments: Scanner.allCases)
    func aMethodNamedTestCountsInAnyType(scanner: Scanner) {
        let facts = scanner.scan("struct Plain { func make() {} }\nclass Old { func testIt() {} }")
        #expect(facts.declaresTests)
        #expect(facts.testCounts == ["Old": 1])
    }

    @Test(arguments: Scanner.allCases)
    func aFileWithoutTestsCountsNone(scanner: Scanner) {
        let facts = scanner.scan("struct Plain { func make() {} }\nfunc helper() {}")
        #expect(facts.testCounts.isEmpty)
        #expect(facts.testCount == 0)
    }
}
