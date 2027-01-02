@testable import ConventionsCore
import Testing

@Suite struct NestedGuardTests {
    @Test func findsAGuardInsideAnIfAGuardsElseOrACase() {
        let source = """
        func f() {
            if a {
                guard b else {
                    return
                }
            }
            guard c else {
                guard d else {
                    return
                }
                return
            }
            switch e {
            case 1:
                guard g else {
                    return
                }
            default:
                break
            }
        }
        """
        let violations = Check.violations(of: NestedGuard(), in: source)
        #expect(violations.map(\.line) == [3, 8, 15])
        #expect(violations.last?.message == "a guard in a case: put the condition in the case's pattern")
    }

    @Test func leavesAGuardInAClosureInsideAnIfAlone() {
        let source = """
        if a {
            let f = {
                guard b else {
                    return
                }
            }
        }
        """
        #expect(Check.lines(of: NestedGuard(), in: source).isEmpty)
    }
}
