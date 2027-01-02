@testable import ConventionsCore
import Testing

@Suite struct AlignmentTests {
    @Test func findsPaddingIntoColumns() {
        let source = """
        let model     = self.model
        let affected = x  // a comment
        let spaced = [1: "one",   2: "two"]
        """
        let violations = Check.violations(of: Alignment(), in: source)
        #expect(violations.map(\.line) == [1, 2, 3])
        #expect(violations.map(\.column) == [10, 17, 24])
    }

    @Test func leavesIndentationStringsCommentsAndLineEndsAlone() {
        let source = "func f() {\n    let a = \"x    y\" // a    b\n    let b = 1  \n}\n"
        #expect(Check.lines(of: Alignment(), in: source).isEmpty)
    }
}
