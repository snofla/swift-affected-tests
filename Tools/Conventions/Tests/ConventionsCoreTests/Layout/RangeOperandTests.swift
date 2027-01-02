@testable import ConventionsCore
import Testing

@Suite struct RangeOperandTests {
    @Test func findsAnOperandThatIsAnExpression() {
        let source = """
        let a = s[i..<i + count]
        let b = s[i - 1..<j]
        let c = s[i..<(i + count)]
        let d = s[i..<s.endIndex]
        """
        #expect(Check.lines(of: RangeOperand(), in: source) == [1, 2])
    }
}
