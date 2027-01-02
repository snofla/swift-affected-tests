@testable import ConventionsCore
import Testing

@Suite struct TabsTests {
    @Test func findsATabAndItsColumn() {
        let findings = Check.findings(of: Tabs(), in: "let a = 1\n  \tlet b = 2\n")
        #expect(findings.map(\.line) == [2])
        #expect(findings.map(\.column) == [3])
    }

    @Test func findsNoneInSpaces() {
        #expect(Check.lines(of: Tabs(), in: "func f() {\n    let b = 2\n}\n").isEmpty)
    }
}
