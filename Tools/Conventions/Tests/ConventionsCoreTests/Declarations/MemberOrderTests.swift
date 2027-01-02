@testable import ConventionsCore
import Testing

@Suite struct MemberOrderTests {
    @Test func acceptsCasesNestedTypesInitializersMethodsThenProperties() {
        let source = """
        enum E {
            case a
            struct Nested {}
            typealias Name = String
            init() {}
            static func make() -> E { .a }
            subscript(index: Int) -> Int { index }
            static let all = [E.a]
            var name: String { "a" }
        }
        """
        #expect(Check.lines(of: MemberOrder(), in: source).isEmpty)
    }

    @Test func findsAMemberBelowALaterGroup() {
        let source = """
        struct S {
            var computed: Int { 1 }
            func f() {}
            init() {}
            struct Late {}
        }
        """
        let violations = Check.violations(of: MemberOrder(), in: source)
        #expect(violations.map(\.line) == [3, 4, 5])
        #expect(violations.first?.message.hasPrefix("this method is below a property") == true)
    }

    @Test func readsMembersInsideAnIfAsMembersOfTheType() {
        let source = """
        struct S {
            let a: Int
            #if DEBUG
            func f() {}
            #endif
        }
        """
        #expect(Check.lines(of: MemberOrder(), in: source) == [4])
    }
}
