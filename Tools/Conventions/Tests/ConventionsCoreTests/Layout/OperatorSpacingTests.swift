@testable import ConventionsCore
import Testing

@Suite struct OperatorSpacingTests {
    @Test func findsABinaryOperatorOrAnAssignmentWithoutSpaces() {
        let source = """
        let hidden = count-10
        var a = 1
        a=2
        """
        #expect(Check.lines(of: OperatorSpacing(), in: source) == [1, 3])
    }

    @Test func findsATernaryWithoutSpaces() {
        #expect(Check.lines(of: OperatorSpacing(), in: "let a = b ? c:d") == [1])
    }

    @Test func acceptsSpacesLineBreaksRangesAndUnaryOperators() {
        let source = """
        let a = b + c
        let d = e
            && !f
        let g = h[1..<i]
        let j = k ? l : -m
        """
        #expect(Check.lines(of: OperatorSpacing(), in: source).isEmpty)
    }
}
