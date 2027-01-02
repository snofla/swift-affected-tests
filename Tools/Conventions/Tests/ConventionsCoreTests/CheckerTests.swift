@testable import ConventionsCore
import Testing

@Suite struct CheckerTests {
    @Test func findsWhatEveryRuleFindsSortedByFileAndLine() {
        let files = [
            SourceFile(path: "B.swift", text: "let a = b!\n"),
            SourceFile(path: "A.swift", text: "let a = b!  \n"),
        ]
        let violations = Checker().violations(in: files)
        #expect(violations.map(\.description) == [
            "A.swift:1:10: [ForceUnwrap] no force unwrap: throw, return nil, or name the missing case with guard let",
            "A.swift:1:11: [TrailingWhitespace] end a line with its last character, never a space or a tab",
            "B.swift:1:10: [ForceUnwrap] no force unwrap: throw, return nil, or name the missing case with guard let",
        ])
    }

    @Test func keepsWhatAnAllowanceAllowsOnItsLineOrTheNext() {
        let source = """
        let a = b! // conventions:disable ForceUnwrap -- b is set just above.
        // conventions:disable ForceUnwrap -- c is a literal.
        let c = d!
        let e = f!
        """
        let violations = Checker(rules: [ForceUnwrap()]).violations(in: [SourceFile(path: "A.swift", text: source)])
        #expect(violations.map(\.line) == [4])
    }

    @Test func findsAnAllowanceWithoutARuleOrAReasonOrAViolation() {
        let source = """
        let a = b! // conventions:disable Unwrap -- a typo.
        let c = d! // conventions:disable ForceUnwrap
        // conventions:disable ForceUnwrap -- nothing to allow.
        let e = 1
        """
        let violations = Checker(rules: [ForceUnwrap()]).violations(in: [SourceFile(path: "A.swift", text: source)])
        let allowances = violations.filter { violation in violation.rule == "Allowance" }
        #expect(allowances.map(\.message) == [
            "an allowance names a rule: \"Unwrap\" is none",
            "an allowance says why the code breaks the rule",
            "the allowance allows nothing: remove it",
        ])
        #expect(violations.filter { violation in violation.rule == "ForceUnwrap" }.map(\.line) == [1, 2])
    }

    @Test func runsOnlyTheRulesItIsGiven() {
        let checker = Checker(rules: [Tabs()])
        #expect(checker.violations(in: [SourceFile(path: "A.swift", text: "let a = b!\n")]).isEmpty)
    }
}
