@testable import ConventionsCore
import Testing

@Suite struct SelfQualificationTests {
    @Test func findsABareMemberAndSaysWhichQualifier() {
        let source = """
        struct S {
            func f() -> Int {
                g() + count + Self.h() + limit
            }

            func g() -> Int { 1 }
            static func h() -> Int { 2 }
            let count: Int
            static let limit = 3
        }
        """
        let violations = Check.violations(of: SelfQualification(), in: source)
        #expect(violations.map(\.line) == [3, 3, 3])
        #expect(violations.map(\.message) == [
            "write self.g: a member is always qualified",
            "write self.count: a member is always qualified",
            "write Self.limit: a member is always qualified",
        ])
    }

    @Test func leavesNamesThatParametersLocalsAndPatternsBindAlone() {
        let source = """
        struct S {
            init(count: Int) {
                self.count = count
            }

            func f(count: Int) -> Int {
                let g = 1
                let values = [1].map { limit in limit + g }
                guard let first = values.first else {
                    return count
                }
                if case let limit? = Optional(first) {
                    return limit
                }
                for value in values {
                    _ = value
                }
                return first
            }

            func g() -> Int { 1 }
            let count: Int
            let limit: Int
            let value: Int
            let first: Int
        }
        """
        #expect(Check.lines(of: SelfQualification(), in: source).isEmpty)
    }

    @Test func knowsMembersDeclaredInAnExtension() {
        let source = """
        struct S {
            func f() -> Int {
                extra
            }
        }

        extension S {
            var extra: Int { 1 }
        }
        """
        #expect(Check.lines(of: SelfQualification(), in: source) == [3])
    }

    @Test func leavesMemberAccessesKeyPathsAndStaticContextsAlone() {
        let source = """
        struct S {
            static func make() -> [Int] {
                [S(count: 1)].map(\\.count) + [other.count]
            }

            let count: Int
            let other: S
        }
        """
        #expect(Check.lines(of: SelfQualification(), in: source).isEmpty)
    }
}
