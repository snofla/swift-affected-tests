@testable import ConventionsCore
import Testing

@Suite struct ClosureDefaultTests {
    @Test func findsAClosureAsADefaultValue() {
        let source = """
        func a(read: @escaping (String) -> String = { $0 }) {}
        func b(read: (@Sendable (String) -> String)? = Reader.read) {}
        func c(read: ((String) -> String)? = nil, count: Int = 1) {}
        """
        #expect(Check.lines(of: ClosureDefault(), in: source) == [1, 2])
    }
}
