import SwiftSyntax

/// An operand of a range that is itself an expression is parenthesized, as
/// `i..<(i + count)`.
struct RangeOperand: Rule {
    func violations(in file: SourceFile, index: Index) -> [Violation] {
        file.nodes(InfixOperatorExprSyntax.self).filter { infix in
            TightRange.rangeOperator(of: infix) != nil
        }.flatMap { infix in
            [infix.leftOperand, infix.rightOperand]
        }.filter(Self.isExpression).map { operand in
            self.violation(in: file, at: operand.positionAfterSkippingLeadingTrivia, "parenthesize an operand of a range that is an expression")
        }
    }

    static func isExpression(_ operand: ExprSyntax) -> Bool {
        let kinds: [SyntaxKind] = [.infixOperatorExpr, .ternaryExpr, .asExpr, .isExpr]
        return kinds.contains(operand.kind)
    }

    var group: RuleGroup {
        .layout
    }

    var section: String {
        "A range is written tight, and an expression operand is parenthesized"
    }
}
