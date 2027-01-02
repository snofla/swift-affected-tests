import SwiftSyntax

/// A binary operator, `=` and the ternary's `?` and `:` have a space on each
/// side, or a line break. A range's operator is `TightRange`'s.
struct OperatorSpacing: Rule {
    func violations(in file: SourceFile, index: Index) -> [Violation] {
        let binary = file.nodes(InfixOperatorExprSyntax.self).compactMap(Self.spacedOperator(of:))
        let ternary = file.nodes(TernaryExprSyntax.self).flatMap { ternary in
            [ternary.questionMark, ternary.colon]
        }
        return (binary + ternary).filter { token in
            !Self.isSpaced(token)
        }.map { token in
            self.violation(in: file, at: token.positionAfterSkippingLeadingTrivia, "a space on each side of \(token.text)")
        }
    }

    static func spacedOperator(of infix: InfixOperatorExprSyntax) -> TokenSyntax? {
        let binary = infix.operator.as(BinaryOperatorExprSyntax.self)?.operator
        let assignment = infix.operator.as(AssignmentExprSyntax.self)?.equal
        let token = binary ?? assignment
        guard let token, !TightRange.isRange(token) else {
            return nil
        }
        return token
    }

    static func isSpaced(_ token: TokenSyntax) -> Bool {
        let previous = token.previousToken(viewMode: .sourceAccurate)?.trailingTrivia.hasSpaces ?? false
        let before = previous || token.leadingTrivia.breaksLine
        let after = token.trailingTrivia.hasSpaces || token.endsLine
        return before && after
    }

    var group: RuleGroup {
        .layout
    }

    var section: String {
        "An operator is spaced by its operands"
    }
}
