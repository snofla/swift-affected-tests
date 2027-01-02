import SwiftSyntax

/// A ternary stays on one line: one that needs more is an `if … else`
/// expression, with `if` and `else` on lines of their own.
struct MultiLineTernary: Rule {
    func violations(in file: SourceFile, index: Index) -> [Violation] {
        file.nodes(TernaryExprSyntax.self).filter { ternary in
            file.line(of: ternary.positionAfterSkippingLeadingTrivia) != file.line(of: ternary.endPositionBeforeTrailingTrivia)
        }.map { ternary in
            self.violation(in: file, at: ternary.questionMark.positionAfterSkippingLeadingTrivia, "a ternary over several lines is an if … else expression")
        }
    }

    var group: RuleGroup {
        .declarations
    }

    var section: String {
        "A long ternary is an `if … else` expression over several lines"
    }
}
