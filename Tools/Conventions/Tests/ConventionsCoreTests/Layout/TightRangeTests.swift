@testable import ConventionsCore
import Testing

@Suite struct TightRangeTests {
    @Test func findsASpacedRange() {
        let source = """
        let a = s[i ..< end]
        let b = 1 ... 3
        let c = s[i..<end]
        """
        #expect(Check.lines(of: TightRange(), in: source) == [1, 2])
    }
}
