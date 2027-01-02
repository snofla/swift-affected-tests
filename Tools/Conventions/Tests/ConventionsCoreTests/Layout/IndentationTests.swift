@testable import ConventionsCore
import Testing

@Suite struct IndentationTests {
    @Test func findsAContinuationAlignedUnderTheLineAbove() {
        let source = """
        func f() {
            guard let a = x,
                  let b = y
            else {
                return
            }
        }
        """
        #expect(Check.lines(of: Indentation(), in: source) == [3])
    }

    @Test func leavesStringLiteralsAndBlockCommentsAlone() {
        let source = #"""
        /* A comment
           aligned as it likes. */
        let usage = """
          USAGE: tool
               --help
          """
        """#
        #expect(Check.lines(of: Indentation(), in: source) == [6])
    }
}
