import SwiftSyntax

/// One space goes where the grammar wants one: no run of spaces inside a
/// line, as padding into columns makes. Comments and string literals are
/// left alone.
struct Alignment: Rule {
    func violations(in file: SourceFile, index: Index) -> [Violation] {
        file.tokens.compactMap { token in
            self.violation(after: token, in: file)
        }
    }

    func violation(after token: TokenSyntax, in file: SourceFile) -> Violation? {
        let pieces = token.trailingTrivia.pieces
        let wide = pieces.firstIndex(where: Self.isWide)
        guard let wide, wide < pieces.count - 1 || !token.endsLine else {
            return nil
        }
        let offset = pieces[..<wide].reduce(token.endPositionBeforeTrailingTrivia.utf8Offset) { offset, piece in
            offset + piece.sourceLength.utf8Length
        }
        return self.violation(in: file, at: AbsolutePosition(utf8Offset: offset), "one space, never a run of them that pads into columns")
    }

    static func isWide(_ piece: TriviaPiece) -> Bool {
        guard case .spaces(let count) = piece else {
            return false
        }
        return count > 1
    }

    var group: RuleGroup {
        .layout
    }

    var section: String {
        "No vertical alignment"
    }
}
