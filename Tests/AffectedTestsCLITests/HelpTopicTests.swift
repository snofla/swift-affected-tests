@testable import AffectedTestsCLI
import Foundation
import Testing

/// The help topics, and their copies in `Documentation/` (row 71).
@Suite struct HelpTopicTests {
    /// Each topic's document holds the topic's text word for word, so that
    /// the two can't drift apart.
    @Test(arguments: HelpTopic.allCases)
    func theDocumentHoldsTheTopicsText(topic: HelpTopic) throws {
        let document = try Self.text(of: "Documentation/\(topic.rawValue).md")
        #expect(document.contains("`affected-tests --help \(topic.rawValue)`"))
        #expect(document.contains("```text\n\(topic.text)\n```\n"))
    }

    /// The topics fit a terminal of 100 columns, as the usage does.
    @Test(arguments: HelpTopic.allCases)
    func aTopicsLinesFitAHundredColumns(topic: HelpTopic) {
        let long = topic.text.split(separator: "\n").filter { line in
            line.count > 100
        }
        #expect(long.isEmpty)
    }

    @Test func theTopicsAreListedInOrder() {
        #expect(HelpTopic.names == "map, cases, model and ci")
    }

    /// The text of a file at the package's root.
    private static func text(of file: String) throws -> String {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(file)
        return try String(contentsOf: url, encoding: .utf8)
    }
}
