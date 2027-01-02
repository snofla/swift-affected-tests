@testable import ConventionsCore
import Testing

@Suite struct BrokenListTests {
    @Test func acceptsAListOnOneLineOrWithAnItemOnEachLine() {
        let source = """
        let a = f(x, y)
        let b = f(
            x,
            y
        )
        """
        #expect(Check.lines(of: BrokenList(), in: source).isEmpty)
    }

    @Test func acceptsAListThatBreaksOnlyInsideItsLastItem() {
        let source = """
        let a = f(x, y: [
            1,
        ])
        """
        #expect(Check.lines(of: BrokenList(), in: source).isEmpty)
    }

    @Test func findsItemsThatShareALine() {
        let source = """
        let a = f(x,
                  y)
        let b = f(
            x, y
        )
        """
        #expect(Check.lines(of: BrokenList(), in: source) == [1, 4])
    }

    @Test func findsAClosingParenthesisThatEndsTheLastItemsLine() {
        let source = """
        func f(
            x: Int,
            y: Int) {}
        """
        let violations = Check.violations(of: BrokenList(), in: source)
        #expect(violations.map(\.line) == [3])
        #expect(violations.map(\.message) == ["a list that breaks puts its closing ) on a line of its own"])
    }

    @Test func findsItemsAndAClosingParenthesisIndentedOtherwise() {
        let source = """
        @Test(
                arguments: [1]
        )
        func f() {
            g(
                x
                )
        }
        """
        #expect(Check.lines(of: BrokenList(), in: source) == [2, 7])
    }

    @Test func leavesArrayLiteralsAlone() {
        let source = """
        let keywords = [
            "struct", "class", "enum",
        ]
        """
        #expect(Check.lines(of: BrokenList(), in: source).isEmpty)
    }
}
