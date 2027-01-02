@testable import ConventionsCore
import Testing

@Suite struct OperatorFirstTests {
    @Test func findsAnOperatorThatEndsALine() {
        let source = """
        let a = x ||
            y
        let b = x
            || y
        """
        #expect(Check.lines(of: OperatorFirst(), in: source) == [1])
    }
}
