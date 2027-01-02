@testable import ConventionsCore
import Testing

@Suite struct CaseBodyTests {
    @Test func findsABodyOnThePatternsLine() {
        let source = """
        switch x {
        case 1: f()
        case 2:
            g()
        default: break
        }
        """
        #expect(Check.lines(of: CaseBody(), in: source) == [2, 5])
    }

    @Test func leavesAnEnumsCasesAlone() {
        #expect(Check.lines(of: CaseBody(), in: "enum E {\n    case a(Int), b\n}\n").isEmpty)
    }
}
