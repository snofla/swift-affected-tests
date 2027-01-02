@testable import ConventionsCore
import Testing

@Suite struct CaseConditionTests {
    @Test func findsAnIfThatOnlyExitsAtTheStartOfACase() {
        let source = """
        func f() {
            switch a {
            case 1:
                if b {
                    return
                }
                g()
            case 2:
                if c {
                    g()
                }
            case 3:
                if d {
                    return
                } else {
                    g()
                }
            default:
                g()
                if e {
                    return
                }
            }
        }
        """
        #expect(Check.lines(of: CaseCondition(), in: source) == [4])
    }
}
