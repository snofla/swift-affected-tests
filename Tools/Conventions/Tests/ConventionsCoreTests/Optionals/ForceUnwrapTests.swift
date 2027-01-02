@testable import ConventionsCore
import Testing

@Suite struct ForceUnwrapTests {
    @Test func findsEveryKindOfForceUnwrap() {
        let source = """
        let a = b!
        let c = d as! [String: Any]
        let e = try! f()
        var g: Int!
        """
        #expect(Check.lines(of: ForceUnwrap(), in: source) == [1, 2, 3, 4])
    }

    @Test func leavesNegationInequalityAndOptionalFormsAlone() {
        let source = """
        let a = !b && c != d
        let e = f as? Int
        let g = try? h()
        let i: Int? = nil
        """
        #expect(Check.lines(of: ForceUnwrap(), in: source).isEmpty)
    }
}
