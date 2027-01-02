@testable import ConventionsCore
import Testing

@Suite struct TabsTests {
    @Test func findsATabAndItsColumn() {
        let violations = Check.violations(of: Tabs(), in: "let a = 1\n  \tlet b = 2\n")
        #expect(violations.map(\.line) == [2])
        #expect(violations.map(\.column) == [3])
    }

    @Test func findsNoneInSpaces() {
        #expect(Check.lines(of: Tabs(), in: "func f() {\n    let b = 2\n}\n").isEmpty)
    }
}
