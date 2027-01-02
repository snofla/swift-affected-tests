@testable import ConventionsCore
import Testing

@Suite struct GuardInLoopTests {
    @Test func acceptsContinueOrBreakAfterAtMostOneStep() {
        let source = """
        for x in xs {
            guard x.a else {
                continue
            }
            guard x.b else {
                log(x)
                break
            }
        }
        """
        #expect(Check.lines(of: GuardInLoop(), in: source).isEmpty)
    }

    @Test func findsAnyOtherExit() {
        let source = """
        while true {
            guard a else {
                return
            }
            guard b else {
                log()
                log()
                continue
            }
        }
        """
        #expect(Check.lines(of: GuardInLoop(), in: source) == [2, 5])
    }
}
