@testable import ConventionsCore
import Testing

@Suite struct StoredLetTests {
    @Test func findsAStoredVar() {
        let source = """
        struct S {
            var a: Int
            static var b = 1
            var c: Int {
                didSet {}
            }
            var d: Int {
                1
            }
            let e: Int
        }
        """
        #expect(Check.lines(of: StoredLet(), in: source) == [2, 3, 4])
    }

    @Test func leavesLocalsAndProtocolRequirementsAlone() {
        let source = """
        protocol P {
            var a: Int { get }
        }
        func f() {
            var b = 1
            b += 1
        }
        """
        #expect(Check.lines(of: StoredLet(), in: source).isEmpty)
    }
}
