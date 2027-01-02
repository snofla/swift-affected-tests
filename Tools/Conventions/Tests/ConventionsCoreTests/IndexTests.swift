@testable import ConventionsCore
import Testing

@Suite struct IndexTests {
    @Test func gathersATypesMembersFromItsExtensionsInOtherFiles() {
        let index = Index(files: [
            SourceFile(path: "A.swift", text: "enum Space {\n    struct A {\n        let a: Int\n        static func make() {}\n    }\n}\n"),
            SourceFile(path: "B.swift", text: "extension Space.A {\n    func f() {}\n    init() {}\n}\n"),
        ])
        #expect(index.members["/Space.A"]?.instance == ["a", "f"])
        #expect(index.members["/Space.A"]?.statics == ["make"])
        #expect(index.initialized == ["/Space.A"])
        #expect(index.namespaces == ["/Space"])
    }

    @Test func followsInheritanceThroughTheProtocolsItKnows() {
        let index = Index(files: [
            SourceFile(path: "A.swift", text: "enum Space {\n    protocol Reader: Base {}\n    struct FileReader: Reader {}\n}\nprotocol Base: Sendable {}\n"),
        ])
        #expect(index.inherits("/Space.FileReader") { name in name == "Sendable" })
        #expect(!index.inherits("/Space.FileReader") { name in name == "Codable" })
        #expect(index.resolve("Reader", from: "/Space.FileReader") == "/Space.Reader")
        #expect(index.resolve("Missing", from: "/Space.FileReader") == nil)
    }

    @Test func stopsAtAnInheritanceCycle() {
        let index = Index(files: [SourceFile(path: "A.swift", text: "protocol A: B {}\nprotocol B: A {}\n")])
        #expect(!index.inherits("/A") { name in name == "Sendable" })
    }

    /// Two modules that each declare a `Check` have two types: the struct's
    /// extension is no namespace because the other module's enum is one.
    @Test func keepsTypesOfTheSameNameInTwoModulesApart() {
        let index = Index(files: [
            SourceFile(path: "Sources/Core/Check.swift", text: "public struct Check {\n    let a: Int\n}\nextension Check {\n    func f() {}\n}\n"),
            SourceFile(path: "Tools/Conventions/Tests/CoreTests/Check.swift", text: "enum Check {\n    static func g() {}\n}\n"),
        ])
        #expect(index.members["Sources/Core/Check"]?.instance == ["a", "f"])
        #expect(index.members["Tools/Conventions/Tests/CoreTests/Check"]?.statics == ["g"])
        #expect(index.namespaces == ["Tools/Conventions/Tests/CoreTests/Check"])
    }

    /// An extension in a module that doesn't declare the type extends the
    /// one other module's that does; with two such modules it can't be told
    /// which, and the extension stays apart.
    @Test func givesAnExtensionTheOneModuleThatDeclaresItsType() {
        let extending = SourceFile(path: "Tests/CoreTests/A+Test.swift", text: "extension A {\n    func t() {}\n}\n")
        let one = Index(files: [SourceFile(path: "Sources/Core/A.swift", text: "struct A: Sendable {}\n"), extending])
        #expect(one.key(ofName: "A", in: "Tests/CoreTests") == "Sources/Core/A")
        #expect(one.members["Sources/Core/A"]?.instance == ["t"])
        #expect(one.resolve("A", from: "Tests/CoreTests/B") == "Sources/Core/A")
        let two = Index(files: [
            SourceFile(path: "Sources/Core/A.swift", text: "struct A {}\n"),
            SourceFile(path: "Sources/Other/A.swift", text: "struct A {}\n"),
            extending,
        ])
        #expect(two.key(ofName: "A", in: "Tests/CoreTests") == "Tests/CoreTests/A")
        #expect(two.members["Sources/Core/A"]?.instance == [])
        #expect(two.members["Tests/CoreTests/A"]?.instance == ["t"])
    }
}
