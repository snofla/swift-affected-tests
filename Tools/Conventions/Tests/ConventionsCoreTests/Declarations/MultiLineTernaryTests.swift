@testable import ConventionsCore
import Testing

@Suite struct MultiLineTernaryTests {
    @Test func findsATernaryOverSeveralLines() {
        let source = """
        let a = b
            ? c
            : d
        let e = f ? g : h
        """
        #expect(Check.lines(of: MultiLineTernary(), in: source) == [2])
    }
}
