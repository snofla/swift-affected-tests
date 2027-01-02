@testable import AffectedTestsCore
import SwiftParser
import SwiftSyntax
import Testing

/// How `TokenScanner` tells regex literals from division, checked against
/// Swift's own lexer: in each source, the scanner blanks the code that
/// swift-syntax reads as a regex literal, a string or a comment, and nothing
/// else. The sources are ASCII, so a scalar's offset is its byte's. Item 27
/// of TODOs-Archive.md.
@Suite struct RegexLiteralTests {
    @Test(arguments: Self.sources)
    func blanksWhatSwiftReadsAsLiteralsAndComments(source: String) {
        #expect(Self.blankedByTokenScanner(source) == Self.blankedBySwift(source))
    }

    /// The comparison itself: both sides see a regex literal, a string and
    /// a comment, so that two empty sets don't pass for agreement.
    @Test func bothSidesSeeEachKindOfLiteral() {
        let source = "x = /a/ + \"b\" // c"
        let expected: Set<Int> = [4, 5, 6, 10, 11, 12, 14, 15, 17]
        #expect(Self.blankedBySwift(source) == expected)
        #expect(Self.blankedByTokenScanner(source) == expected)
    }

    /// For every keyword of swift-syntax, a `/` free on both sides after
    /// it, which starts a regex literal after a keyword that isn't a value.
    @Test func aSlashFreeOnBothSidesAfterEachKeyword() {
        let differing = Self.keywords.filter { keyword in
            let source = "\(keyword) / a /"
            return Self.blankedByTokenScanner(source) != Self.blankedBySwift(source)
        }
        #expect(differing.isEmpty)
    }

    /// For every keyword of swift-syntax, a prefix `/` after it.
    @Test func aPrefixSlashAfterEachKeyword() {
        let differing = Self.keywords.filter { keyword in
            let source = "\(keyword) /a/"
            return Self.blankedByTokenScanner(source) != Self.blankedBySwift(source)
        }
        #expect(differing.isEmpty)
    }

    /// The offsets of the scalars that are no whitespace and that
    /// `TokenScanner` blanks.
    static func blankedByTokenScanner(_ source: String) -> Set<Int> {
        let stripped = Array(TokenScanner.stripCommentsAndStrings(source).utf8)
        let offsets = Array(source.utf8).indices.filter { offset in
            stripped[offset] == UInt8(ascii: " ")
        }
        return Self.droppingWhitespace(Set(offsets), in: source)
    }

    /// The offsets of the scalars that are no whitespace and that Swift's
    /// lexer reads as a regex literal, a string or a comment.
    static func blankedBySwift(_ source: String) -> Set<Int> {
        var offsets = Set<Int>()
        for token in Parser.parse(source: source).tokens(viewMode: .sourceAccurate) {
            offsets.formUnion(Self.comments(in: token.leadingTrivia, from: token.position))
            offsets.formUnion(Self.comments(in: token.trailingTrivia, from: token.endPositionBeforeTrailingTrivia))
            if Self.isLiteralPart(token.tokenKind) {
                let start = token.positionAfterSkippingLeadingTrivia.utf8Offset
                offsets.formUnion(start..<token.endPositionBeforeTrailingTrivia.utf8Offset)
            }
        }
        return Self.droppingWhitespace(offsets, in: source)
    }

    /// The offsets of the comments in trivia that starts at `position`.
    static func comments(in trivia: Trivia, from position: AbsolutePosition) -> Set<Int> {
        var offsets = Set<Int>()
        var start = position.utf8Offset
        for piece in trivia {
            let length = piece.sourceLength.utf8Length
            if piece.isComment {
                offsets.formUnion(start..<(start + length))
            }
            start += length
        }
        return offsets
    }

    /// True for a token that is part of a regex literal or a string.
    static func isLiteralPart(_ kind: TokenKind) -> Bool {
        switch kind {
        case .regexSlash, .regexPoundDelimiter, .regexLiteralPattern, .stringQuote, .multilineStringQuote,
            .singleQuote, .stringSegment, .rawStringPoundDelimiter:
            true
        default:
            false
        }
    }

    static func droppingWhitespace(_ offsets: Set<Int>, in source: String) -> Set<Int> {
        let bytes = Array(source.utf8)
        return offsets.filter { offset in
            ![" ", "\n", "\t"].map(UInt8.init(ascii:)).contains(bytes[offset])
        }
    }

    static let sources = [
        // A prefix `/`, in front of its pattern: possible, and a regex when
        // it is well formed.
        "let r = /a{/",
        "f(/a/)",
        "[/a/, /b/]",
        "x = -/a/",
        "/a/",
        "let r = /a\\/{/",
        "let r = /(a)/",
        "let r = /[)]/",
        "let r = /\\)/",
        "let r = /a /",
        "let r = /a)/",
        "let r = /a{\nstruct Inside {}",
        "let r = /a\\\n/",
        "let r = /a//",
        "func pattern() -> Regex<Substring> { return /{/ }",
        "Regex {\n    x\n    /a{/\n}",
        // A `/` right after a token: postfix or binary, never a regex.
        "return/a/",
        "x/a/",
        "x =/a/",
        "\"s\"/a/",
        // Free on both sides: a regex where an expression starts.
        "let r = a / b / c",
        "let r = (a) / b / c",
        "let r = a! / b / c",
        "let r = \"s\" / b / c",
        "let r = 2 / b / c",
        "return / a /",
        "x = / a /",
        "/ a /",
        "reduce(1, /)",
        "[/]",
        "let r = a +/ b /",
        "let pair = (1, / a /)",
        // Where the `/` names an operator.
        "static func /(lhs: Self, rhs: Self) -> Self { lhs }",
        "prefix operator /^/",
        // Extended literals, which may span lines.
        "let r = #/a/#",
        "let r = ##/a/#/##",
        "let r = #/ { \" /#",
        "let r = #/\n  {\n  /#",
        "let r = #/ {\nstruct After {}",
        "let r = #/\n{\nstruct After {}",
        // Comments and strings around a literal.
        "x = /* c */ /a/",
        "x = 1 /* c *//a/",
        "x = \"a\" + /b/",
        "x = #\"a\"#/b/",
    ]

    /// Every keyword of swift-syntax, as its text.
    static let keywords = (UInt8.min...UInt8.max).compactMap(Keyword.init(rawValue:)).map { keyword in
        TokenSyntax.keyword(keyword).text
    }
}
