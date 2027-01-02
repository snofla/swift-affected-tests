@testable import ConventionsCore
import Testing

@Suite struct CaseCommentTests {
    @Test func findsACommentAboveACaseOrAfterItsColon() {
        let source = """
        switch x {
        // One.
        case 1:
            f()
        case 2: // Two.
            g()
        case 3:
            // Three.
            h()
        }
        """
        #expect(Check.lines(of: CaseComment(), in: source) == [3, 5])
    }
}
