@testable import ConventionsCore
import Testing

@Suite struct IndexTests {
    @Test func gathersATypesMembersFromItsExtensionsInOtherFiles() {
        let index = Index(files: [
            SourceFile(path: "A.swift", text: "enum Space {\n    struct A {\n        let a: Int\n        static func make() {}\n    }\n}\n"),
            SourceFile(path: "B.swift", text: "extension Space.A {\n    func f() {}\n    init() {}\n}\n"),
        ])
        #expect(index.members["Space.A"]?.instance == ["a", "f"])
        #expect(index.members["Space.A"]?.statics == ["make"])
        #expect(index.initialized == ["Space.A"])
        #expect(index.namespaces == ["Space"])
    }

    @Test func followsInheritanceThroughTheProtocolsItKnows() {
        let index = Index(files: [
            SourceFile(path: "A.swift", text: "enum Space {\n    protocol Reader: Base {}\n    struct FileReader: Reader {}\n}\nprotocol Base: Sendable {}\n"),
        ])
        #expect(index.inherits("Space.FileReader") { name in name == "Sendable" })
        #expect(!index.inherits("Space.FileReader") { name in name == "Codable" })
        #expect(index.resolve("Reader", from: "Space.FileReader") == "Space.Reader")
        #expect(index.resolve("Missing", from: "Space.FileReader") == nil)
    }

    @Test func stopsAtAnInheritanceCycle() {
        let index = Index(files: [SourceFile(path: "A.swift", text: "protocol A: B {}\nprotocol B: A {}\n")])
        #expect(!index.inherits("A") { name in name == "Sendable" })
    }
}
