@testable import ConventionsCore
import Testing

@Suite struct TrailingWhitespaceTests {
    @Test func findsSpacesAndATabAtTheEndOfALine() {
        let findings = Check.findings(of: TrailingWhitespace(), in: "let a = 1  \nlet b = 2\t\nlet c = 3\n")
        #expect(findings.map(\.line) == [1, 2])
        #expect(findings.map(\.column) == [10, 10])
    }

    @Test func findsABlankLineOfSpaces() {
        #expect(Check.lines(of: TrailingWhitespace(), in: "let a = 1\n    \nlet b = 2\n") == [2])
    }
}
