import SwiftSyntax

/// An expression that breaks at a binary operator puts the operator first on
/// the next line.
struct OperatorFirst: Rule {
    func violations(in file: SourceFile, index: Index) -> [Violation] {
        file.nodes(InfixOperatorExprSyntax.self).compactMap { infix in
            infix.operator.as(BinaryOperatorExprSyntax.self)?.operator
        }.filter(\.endsLine).map { token in
            self.violation(in: file, at: token.positionAfterSkippingLeadingTrivia, "break before the operator, and start the next line with it")
        }
    }

    var group: RuleGroup {
        .layout
    }

    var section: String {
        "An expression that breaks puts the operator first"
    }
}
