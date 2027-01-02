import SwiftSyntax

/// A guard in a loop exits with `continue` or `break`, after at most one
/// statement.
struct GuardInLoop: Rule {
    func violations(in file: SourceFile, index: Index) -> [Violation] {
        file.nodes(GuardStmtSyntax.self).filter { guardStatement in
            Scope(around: guardStatement) == .loop && !Self.exits(guardStatement.body.statements)
        }.map { guardStatement in
            self.violation(in: file, at: guardStatement.elseKeyword.positionAfterSkippingLeadingTrivia, "a guard in a loop exits with continue or break, after at most one step")
        }
    }

    static func exits(_ statements: CodeBlockItemListSyntax) -> Bool {
        let last = statements.last?.item
        let leaves = last?.is(ContinueStmtSyntax.self) == true || last?.is(BreakStmtSyntax.self) == true
        return leaves && statements.count <= 2
    }

    var group: RuleGroup {
        .guardsAndCases
    }

    var section: String {
        "A guard in a loop skips an iteration or ends the loop"
    }
}
