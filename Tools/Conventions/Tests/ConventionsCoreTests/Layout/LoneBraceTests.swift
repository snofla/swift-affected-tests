@testable import ConventionsCore
import Testing

@Suite struct LoneBraceTests {
    @Test func findsAnOpeningBraceOnALineOfItsOwn() {
        let source = """
        func f()
        {
            g()
        }
        """
        #expect(Check.lines(of: LoneBrace(), in: source) == [2])
    }

    @Test func leavesABraceInAStringLiteralAlone() {
        let source = #"""
        let text = """
            {
            """
        """#
        #expect(Check.lines(of: LoneBrace(), in: source).isEmpty)
    }
}
