@testable import ConventionsCore
import Testing

@Suite struct WrittenInitializerTests {
    @Test func findsAStructThatReliesOnItsMemberwiseInitializer() {
        let source = """
        struct Pair {
            let old: String
            let new: String
        }
        """
        #expect(Check.lines(of: WrittenInitializer(), in: source) == [1])
    }

    @Test func acceptsAnInitializerInTheTypeOrAnExtension() {
        let source = """
        struct A {
            init(a: Int) {
                self.a = a
            }

            let a: Int
        }

        struct B {
            let b: Int
        }

        extension B {
            init() {
                self.b = 0
            }
        }
        """
        #expect(Check.lines(of: WrittenInitializer(), in: source).isEmpty)
    }

    @Test func leavesDecodedTypesAndTypesWithoutSuchPropertiesAlone() {
        let source = """
        struct Describe: Decodable {
            let name: String
        }

        struct Suite {
            let fixture = 1
            static let shared: Int = 2
            var computed: Int { 3 }
        }
        """
        #expect(Check.lines(of: WrittenInitializer(), in: source).isEmpty)
    }
}
