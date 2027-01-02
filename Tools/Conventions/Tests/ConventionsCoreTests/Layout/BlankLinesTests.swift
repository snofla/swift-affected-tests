@testable import ConventionsCore
import Testing

@Suite struct BlankLinesTests {
    @Test func wantsOneBlankLineAfterTheImportsAndTwoBetweenDeclarations() {
        let source = """
        import Foundation
        struct A {}

        struct B {}


        struct C {}
        """
        #expect(Check.lines(of: BlankLines(), in: source) == [2, 4])
    }

    @Test func countsAnImportOnlyIfAsTheImports() {
        let source = """
        import Foundation
        #if canImport(Glibc)
        import Glibc
        #endif

        struct A {}
        """
        #expect(Check.lines(of: BlankLines(), in: source).isEmpty)
    }

    @Test func takesAMarkCommentWithTheBlankLinesAboveIt() {
        let source = """
        struct A {}


        // MARK: More
        struct B {}
        """
        #expect(Check.lines(of: BlankLines(), in: source).isEmpty)
    }

    @Test func wantsOneBlankLineBetweenMembersAndLetsStoredPropertiesStandTogether() {
        let source = """
        struct A {
            init() {}
            func f() {}


            func g() {}

            let a: Int
            let b = [
                1,
            ]
            var c: Int {
                1
            }
        }
        """
        #expect(Check.lines(of: BlankLines(), in: source) == [3, 6, 12])
    }

    @Test func wantsTwoBlankLinesBetweenTheTypesOfANamespace() {
        let source = """
        enum Space {
            struct A {}


            struct B {}

            struct C {}
            static func f() {}
        }


        extension Space {
            struct D {}
            struct E {}
        }
        """
        #expect(Check.lines(of: BlankLines(), in: source) == [7, 8, 14])
    }

    /// A namespace in another module, of the same name as a struct, doesn't
    /// make the struct's extension one.
    @Test func takesANamespaceOnlyFromItsOwnModule() {
        let files = [
            SourceFile(path: "Sources/Core/Check.swift", text: "struct Check {}\n\n\nextension Check {\n    struct A {}\n\n    struct B {}\n}\n"),
            SourceFile(path: "Tests/CoreTests/Check.swift", text: "enum Check {\n    static func f() {}\n}\n"),
        ]
        #expect(Checker(rules: [BlankLines()]).violations(in: files).isEmpty)
    }

    @Test func findsMoreThanTwoBlankLinesInARowOnce() {
        let source = "func f() {\n    a()\n\n\n\n\n    b()\n}\n"
        #expect(Check.lines(of: BlankLines(), in: source) == [5])
    }
}
