@testable import ConventionsCore
import Testing

@Suite struct SourceFileTests {
    @Test func marksTheLinesInsideStringLiteralsAndBlockComments() {
        let source = #"""
        let a = """
            text
            """
        /* one
           two */
        let b = 1
        """#
        #expect(SourceFile(path: "A.swift", text: source).literalLines == [2, 5])
    }

    @Test func findsLineAndBlockCommentsWithTheirPlaces() {
        let file = SourceFile(path: "A.swift", text: "let a = 1 // one\n/* two */\nlet b = 2\n")
        #expect(file.comments.map(\.text) == ["// one", "/* two */"])
        #expect(file.comments.map { comment in file.line(of: comment.position) } == [1, 2])
        #expect(file.comments.map(\.isBlock) == [false, true])
    }

    @Test func knowsAMainFile() {
        #expect(SourceFile(path: "Sources/tool/main.swift", text: "").isMain)
        #expect(SourceFile(path: "main.swift", text: "").isMain)
        #expect(!SourceFile(path: "Sources/tool/domain.swift", text: "").isMain)
    }

    @Test func knowsItsModuleFromItsPath() {
        #expect(SourceFile(path: "Sources/AffectedTestsCore/Check.swift", text: "").module == "Sources/AffectedTestsCore")
        #expect(SourceFile(path: "Tests/CoreTests/Fixtures/A.swift", text: "").module == "Tests/CoreTests")
        #expect(SourceFile(path: "Tools/Conventions/Sources/ConventionsCore/Rule.swift", text: "").module == "Tools/Conventions/Sources/ConventionsCore")
        #expect(SourceFile(path: "Plugins/Plugin/plugin.swift", text: "").module == "Plugins/Plugin")
        #expect(SourceFile(path: "Package.swift", text: "").module == "")
        #expect(SourceFile(path: "Scripts/Sources/a.swift", text: "").module == "Scripts/Sources")
    }
}
