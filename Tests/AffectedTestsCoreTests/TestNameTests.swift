import AffectedTestsCore
import Testing

/// How a name is spelled in a test's ID, and how a test's name is divided
/// (row 34), as `swift test list` printed them with Swift 6.2.
@Suite struct TestNameTests {
    @Test(arguments: [
        ("adds two numbers", "`adds two numbers`"),
        ("1st", "`1st`"),
        ("a-b", "`a-b`"),
        ("_", "`_`"),
        ("", "``"),
        ("default", "default"),
        ("café", "café"),
        ("_private", "_private"),
        ("init", "init"),
        ("self", "self"),
    ])
    func aTypesNameKeepsBackticksOnlyWhenItIsNoIdentifier(name: String, spelled: String) {
        #expect(TestName.spelled(name) == spelled)
    }

    @Test(arguments: [
        ("init", "`init`"),
        ("self", "`self`"),
        ("Self", "`Self`"),
        ("_", "`_`"),
        ("hard case", "`hard case`"),
        ("deinit", "deinit"),
        ("subscript", "subscript"),
        ("hardCase", "hardCase"),
    ])
    func aTestFunctionsNameAlsoKeepsThemForWhatMeansSomethingElseAfterADot(name: String, spelled: String) {
        #expect(TestName.spelledAsMember(name) == spelled)
    }

    @Test func aSeparatorInsideBackticksDividesNothing() {
        #expect(TestName.components(of: "Suite/`a/b`()", separatedBy: "/") == ["Suite", "`a/b`()"])
        #expect(TestName.components(of: "CoreTests.`a.b`.Inner", separatedBy: ".") == ["CoreTests", "`a.b`", "Inner"])
        #expect(TestName.components(of: "a//b", separatedBy: "/") == ["a", "", "b"])
        #expect(TestName.components(of: "", separatedBy: "/") == [""])
    }

    @Test func theBaseNameEndsAtTheFirstParenthesisOutsideBackticks() {
        #expect(TestName.baseName(of: "freeAdd()") == "freeAdd")
        #expect(TestName.baseName(of: "`f(x)`(value:)") == "`f(x)`")
        #expect(TestName.baseName(of: "plain") == "plain")
    }
}
