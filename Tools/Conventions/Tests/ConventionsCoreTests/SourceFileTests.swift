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
}
