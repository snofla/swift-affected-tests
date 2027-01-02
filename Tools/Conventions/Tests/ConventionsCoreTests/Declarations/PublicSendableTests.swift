@testable import ConventionsCore
import Testing

@Suite struct PublicSendableTests {
    @Test func findsAPublicStructAndAnEnumWithCasesThatDontStateSendable() {
        let source = """
        public struct A {}
        public enum B {
            case b
        }
        public enum Namespace {}
        struct Internal {}
        """
        #expect(Check.lines(of: PublicSendable(), in: source) == [1, 2])
    }

    @Test func acceptsSendableErrorsAndProtocolsThatInheritSendable() {
        let source = """
        public struct A: Equatable, Sendable {}
        public struct Failure: Error {}
        public enum Space {
            public protocol Reader: Sendable {}
            public struct FileReader: Reader {}
        }
        extension Space {
            public struct Other: Reader {}
        }
        public struct Later {}
        extension Later: Sendable {}
        """
        #expect(Check.lines(of: PublicSendable(), in: source).isEmpty)
    }

    @Test func findsAPublicClosureThatIsntSendable() {
        let source = """
        public struct A: Sendable {
            public let read: (String) -> String
            public let write: (@Sendable (String) -> Void)?
            let internalRead: (String) -> String
        }
        public extension A {
            struct B: Sendable {
                let c: Int
            }
        }
        """
        #expect(Check.lines(of: PublicSendable(), in: source) == [2])
    }

    @Test func takesAPublicExtensionsAccessForItsMembers() {
        #expect(Check.lines(of: PublicSendable(), in: "public extension A {\n    struct B {}\n}\n") == [2])
    }
}
