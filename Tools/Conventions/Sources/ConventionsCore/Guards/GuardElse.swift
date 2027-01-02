import SwiftSyntax

/// A guard's else body is one statement. A guard in a loop is
/// `GuardInLoop`'s, and one in a closure is left alone.
struct GuardElse: Rule {
    func violations(in file: SourceFile, index: Index) -> [Violation] {
        file.nodes(GuardStmtSyntax.self).filter { guardStatement in
            Scope(around: guardStatement) == .function && guardStatement.body.statements.count != 1
        }.map { guardStatement in
            self.violation(in: file, at: guardStatement.elseKeyword.positionAfterSkippingLeadingTrivia, "a guard's else is one statement: name the step in a function, and return it")
        }
    }

    var group: RuleGroup {
        .guardsAndCases
    }

    var section: String {
        "A guard's else body is one statement"
    }
}
