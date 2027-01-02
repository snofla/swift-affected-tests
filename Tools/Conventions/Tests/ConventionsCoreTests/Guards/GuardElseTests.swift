@testable import ConventionsCore
import Testing

@Suite struct GuardElseTests {
    @Test func findsAnElseOfMoreThanOneStatement() {
        let source = """
        func f() -> Int {
            guard a else {
                log()
                return 0
            }
            guard b else {
                return self.fallback()
            }
            return 1
        }
        """
        #expect(Check.lines(of: GuardElse(), in: source) == [2])
    }

    @Test func leavesClosuresAndLoopsToTheirOwnRules() {
        let source = """
        let f = {
            guard a else {
                log()
                return
            }
        }
        for x in xs {
            guard x else {
                log()
                continue
            }
        }
        """
        #expect(Check.lines(of: GuardElse(), in: source).isEmpty)
    }
}
