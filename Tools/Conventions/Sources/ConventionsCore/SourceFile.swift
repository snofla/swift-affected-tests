import SwiftOperators
import SwiftParser
import SwiftSyntax

/// A Swift file, parsed once, with what the rules look at: its lines, its
/// syntax tree with the standard operators folded, and its comments.
struct SourceFile {
    /// A comment, and where it starts.
    struct Comment {
        init(text: String, position: AbsolutePosition, isBlock: Bool) {
            self.text = text
            self.position = position
            self.isBlock = isBlock
        }

        let text: String
        let position: AbsolutePosition
        /// A `/* … */` comment, which can span lines.
        let isBlock: Bool
    }

    init(path: String, text: String) {
        let parsed = Parser.parse(source: text)
        let folded = OperatorTable.standardOperators.foldAll(parsed) { _ in }
        let tree = folded.as(SourceFileSyntax.self) ?? parsed
        let tokens = Array(tree.tokens(viewMode: .sourceAccurate))
        let converter = SourceLocationConverter(fileName: path, tree: tree)
        let nodes = Syntax(tree).descendants
        let comments = tokens.flatMap(Self.comments(around:))
        self.path = path
        self.lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        self.tree = tree
        self.tokens = tokens
        self.nodes = nodes
        self.comments = comments
        self.converter = converter
        self.literalLines = Self.literalLines(nodes: nodes, comments: comments, converter: converter)
    }

    /// Every node of a kind, in the order of the file.
    func nodes<Node: SyntaxProtocol>(_ kind: Node.Type) -> [Node] {
        self.nodes.compactMap { node in
            node.as(Node.self)
        }
    }

    func location(of position: AbsolutePosition) -> SourceLocation {
        self.converter.location(for: position)
    }

    func line(of position: AbsolutePosition) -> Int {
        self.location(of: position).line
    }

    /// The column a node's first token starts at, counted from 1.
    func column(of node: some SyntaxProtocol) -> Int {
        self.location(of: node.positionAfterSkippingLeadingTrivia).column
    }

    /// The spaces that indent the line a position is on.
    func indentation(ofLineAt position: AbsolutePosition) -> Int {
        let line = self.lines[self.line(of: position) - 1]
        return line.prefix { character in
            character == " "
        }.count
    }

    /// `(number, text)` for every line, counted from 1.
    var numberedLines: [(number: Int, text: String)] {
        zip(1..., self.lines).map { line in
            (number: line.0, text: line.1)
        }
    }

    /// Whether the file is a program's `main.swift`, which starts with
    /// top-level code.
    var isMain: Bool {
        self.path == "main.swift" || self.path.hasSuffix("/main.swift")
    }

    /// The module the file belongs to, as SwiftPM lays a package out: its
    /// path up to the folder under the last `Sources`, `Tests` or `Plugins`,
    /// as `Sources/AffectedTestsCore`; the file's folder otherwise.
    var module: String {
        let folders = self.path.split(separator: "/", omittingEmptySubsequences: false).dropLast()
        let root = folders.indices.last { position in
            ["Sources", "Tests", "Plugins"].contains(folders[position]) && position + 1 < folders.endIndex
        }
        let end = root.map { root in root + 2 } ?? folders.endIndex
        return folders[..<end].joined(separator: "/")
    }

    let path: String
    let lines: [String]
    let tree: SourceFileSyntax
    let tokens: [TokenSyntax]
    /// Every node of the tree, in the order of the file.
    let nodes: [Syntax]
    let comments: [Comment]
    let converter: SourceLocationConverter
    /// The lines inside a multi-line string literal or a block comment, past
    /// their first: text, not code, so the rules of layout leave them alone.
    let literalLines: Set<Int>
}


extension SourceFile {
    static func comments(around token: TokenSyntax) -> [Comment] {
        let leading = Self.comments(in: token.leadingTrivia, from: token.position)
        let trailing = Self.comments(in: token.trailingTrivia, from: token.endPositionBeforeTrailingTrivia)
        return leading + trailing
    }

    static func comments(in trivia: Trivia, from start: AbsolutePosition) -> [Comment] {
        let offsets = trivia.pieces.reduce(into: [start.utf8Offset]) { offsets, piece in
            offsets.append(offsets[offsets.count - 1] + piece.sourceLength.utf8Length)
        }
        return zip(trivia.pieces, offsets).compactMap { piece, offset in
            Self.comment(piece, at: AbsolutePosition(utf8Offset: offset))
        }
    }

    static func comment(_ piece: TriviaPiece, at position: AbsolutePosition) -> Comment? {
        switch piece {
        case .lineComment(let text), .docLineComment(let text):
            Comment(text: text, position: position, isBlock: false)
        case .blockComment(let text), .docBlockComment(let text):
            Comment(text: text, position: position, isBlock: true)
        default:
            nil
        }
    }

    static func literalLines(nodes: [Syntax], comments: [Comment], converter: SourceLocationConverter) -> Set<Int> {
        let strings = nodes.compactMap { node in
            node.as(StringLiteralExprSyntax.self)
        }.filter { literal in
            literal.openingQuote.tokenKind == .multilineStringQuote
        }.flatMap { literal in
            let opening = converter.location(for: literal.openingQuote.endPositionBeforeTrailingTrivia).line
            let closing = converter.location(for: literal.closingQuote.positionAfterSkippingLeadingTrivia).line
            return Array((opening + 1)..<max(opening + 1, closing))
        }
        let blocks = comments.filter(\.isBlock).flatMap { comment in
            let first = converter.location(for: comment.position).line
            let last = converter.location(for: comment.position.advanced(by: comment.text.utf8.count)).line
            return Array((first + 1)..<max(first + 1, last + 1))
        }
        return Set(strings + blocks)
    }
}
