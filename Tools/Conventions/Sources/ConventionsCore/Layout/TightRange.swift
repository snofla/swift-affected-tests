import SwiftSyntax

/// A range is written tight, as `a..<b`.
struct TightRange: Rule {
    func violations(in file: SourceFile, index: Index) -> [Violation] {
        file.nodes(InfixOperatorExprSyntax.self).compactMap(Self.rangeOperator(of:)).filter { token in
            let previous = token.previousToken(viewMode: .sourceAccurate)?.trailingTrivia.hasSpaces ?? false
            return previous || token.trailingTrivia.hasSpaces
        }.map { token in
            self.violation(in: file, at: token.positionAfterSkippingLeadingTrivia, "write a range tight, as a\(token.text)b")
        }
    }

    static func rangeOperator(of infix: InfixOperatorExprSyntax) -> TokenSyntax? {
        let token = infix.operator.as(BinaryOperatorExprSyntax.self)?.operator
        guard let token, Self.isRange(token) else {
            return nil
        }
        return token
    }

    static func isRange(_ token: TokenSyntax) -> Bool {
        token.text == "..<" || token.text == "..."
    }

    var group: RuleGroup {
        .layout
    }

    var section: String {
        "A range is written tight, and an expression operand is parenthesized"
    }
}
