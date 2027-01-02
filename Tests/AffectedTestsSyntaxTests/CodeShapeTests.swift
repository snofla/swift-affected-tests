import AffectedTestsCore
import AffectedTestsSyntax
import Testing

/// Whether a change to a file touches only its comments and white space, as
/// each scanner's code shape tells (row 62).
@Suite struct CodeShapeTests {
    @Test(arguments: Scanner.allCases, [
        "/// Adds.", "/// Adds two numbers.",
        "// the sum", "/* the sum */",
        "import Foundation\n", "import Foundation\n// One more line.\n",
        "/// Adds.", "/* A block /* nested */ comment. */\n/// Adds.",
    ].pairs)
    func aChangeToCommentsOnlyChangesNoCode(scanner: Scanner, change: Pair) {
        #expect(scanner.changesOnlyTrivia(in: Self.source, replacing: change.old, with: change.new))
    }

    @Test(arguments: Scanner.allCases, [
        "    let total", "        let total",
        "    return total\n", "    return total   \n\n\n",
        "(_ a: Int, _ b: Int)", "(_ a:Int,_ b:Int)",
        "func add(", "func  add(",
    ].pairs)
    func aChangeToWhiteSpaceOnlyChangesNoCode(scanner: Scanner, change: Pair) {
        #expect(scanner.changesOnlyTrivia(in: Self.source, replacing: change.old, with: change.new))
    }

    @Test(arguments: Scanner.allCases, [
        "a + b", "a - b",
        "let total", "var total",
        "return total", "return total + 0",
        "\"hello, world\"", "\"hello,  world\"",
        "\"hello, world\"", "\"hello, // world\"",
        "\"hello, world\"", "#\"hello, world\"#",
        "\"hello, world\"", "\"hello, \\(1) world\"",
    ].pairs)
    func aChangeToATokenOrALiteralChangesCode(scanner: Scanner, change: Pair) {
        #expect(!scanner.changesOnlyTrivia(in: Self.source, replacing: change.old, with: change.new))
    }

    /// White space inside backticks is part of a raw identifier (row 34):
    /// `` `adds two` `` and `` `adds  two` `` name different tests.
    @Test(arguments: Scanner.allCases)
    func whiteSpaceInARawIdentifierIsCode(scanner: Scanner) {
        let source = "@Test func `adds two`() {}\n"
        #expect(!scanner.changesOnlyTrivia(from: source, to: "@Test func `adds  two`() {}\n"))
        #expect(scanner.changesOnlyTrivia(from: source, to: "@Test  func `adds two`()  {}\n"))
    }

    /// White space that decides how code reads is code: around an operator,
    /// whether it is prefix or binary, and before a parenthesis, whether it
    /// calls what comes before it.
    @Test(arguments: Scanner.allCases, [
        ("let x = a - b\n", "let x = a -b\n"),
        ("let x = f(1)\n", "let x = f\n(1)\n"),
        ("let x = \"\"\"\n  a\n  \"\"\"\n", "let x = \"\"\"\n    a\n  \"\"\"\n"),
        ("let x = \"a \\(f( 1 )) b\"\n", "let x = \"a \\(g( 1 )) b\"\n"),
    ])
    func whiteSpaceThatDecidesHowCodeReadsIsCode(scanner: Scanner, sources: (old: String, new: String)) {
        #expect(!scanner.changesOnlyTrivia(from: sources.old, to: sources.new))
    }

    /// Lines that a comment moves count where the code uses where it is, as
    /// `#line`, `#column`, `#sourceLocation` and `SourceLocation` do, and
    /// nowhere else. A comment changed in its place moves nothing.
    @Test(arguments: Scanner.allCases, [
        ("let line = #line\n", true),
        ("let column = #column\n", true),
        ("#sourceLocation(file: \"a.swift\", line: 1)\nlet x = 1\n#sourceLocation()\n", true),
        ("let here = SourceLocation(fileID: \"a/b.swift\", filePath: \"/b.swift\", line: 1, column: 1)\n", true),
        ("let line = 1\n", false),
    ])
    func movedLinesCountWhereTheCodeUsesWhereItIs(scanner: Scanner, code: (source: String, usesPositions: Bool)) {
        let source = "// A comment.\n" + code.source
        #expect(scanner.changesOnlyTrivia(from: source, to: "// Another comment.\n" + code.source))
        #expect(scanner.changesOnlyTrivia(from: source, to: "// A comment\n// over two lines.\n" + code.source) == !code.usesPositions)
    }

    /// White space within a line moves what `#column` gives.
    @Test(arguments: Scanner.allCases)
    func whiteSpaceInALineCountsWhereTheCodeUsesWhereItIs(scanner: Scanner) {
        #expect(!scanner.changesOnlyTrivia(from: "let column = #column\n", to: "let column =  #column\n"))
        #expect(scanner.changesOnlyTrivia(from: "let column = 1\n", to: "let column =  1\n"))
    }

    static let source = """
        import Foundation

        /// Adds.
        func add(_ a: Int, _ b: Int) -> Int {
            let total = a + b // the sum
            return total
        }

        let greeting = "hello, world"
        """
}


/// Two versions of a part of a source.
struct Pair: Sendable, CustomTestStringConvertible {
    init(old: String, new: String) {
        self.old = old
        self.new = new
    }

    let old: String
    let new: String

    var testDescription: String {
        "\(self.old.debugDescription) → \(self.new.debugDescription)"
    }
}


extension Array where Element == String {
    /// The strings two by two, each an old and a new version.
    var pairs: [Pair] {
        stride(from: 0, to: self.count - 1, by: 2).map { index in
            Pair(old: self[index], new: self[index + 1])
        }
    }
}


extension Scanner {
    /// True when `new` differs from `old` only in comments and white space,
    /// as the scanner's code shape tells.
    func changesOnlyTrivia(from old: String, to new: String) -> Bool {
        switch self {
        case .token:
            TokenScanner.changesOnlyTrivia(from: old, to: new)
        case .syntax:
            SyntaxScanner.changesOnlyTrivia(from: old, to: new)
        }
    }

    /// True when `source`, with its only `old` replaced by `new`, differs
    /// from `source` only in comments and white space.
    func changesOnlyTrivia(in source: String, replacing old: String, with new: String) -> Bool {
        #expect(source.components(separatedBy: old).count == 2, "\(old.debugDescription) is in the source once")
        return self.changesOnlyTrivia(from: source, to: source.replacingOccurrences(of: old, with: new))
    }
}
