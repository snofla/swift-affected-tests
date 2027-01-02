import SwiftSyntax

/// A case's condition is in its pattern: its body doesn't start with an
/// `if` that only exits. A guard in a case is `NestedGuard`'s.
struct CaseCondition: Rule {
    func violations(in file: SourceFile, index: Index) -> [Violation] {
        file.nodes(SwitchCaseSyntax.self).compactMap { switchCase in
            switchCase.statements.first.flatMap(Self.exitingIf(_:))
        }.map { ifExpression in
            self.violation(in: file, at: ifExpression.positionAfterSkippingLeadingTrivia, "an if that only exits, at the start of a case: put the condition in the case's pattern, as case … where")
        }
    }

    /// The statement as an `if` without an else whose body only exits.
    static func exitingIf(_ statement: CodeBlockItemSyntax) -> IfExprSyntax? {
        let expression = statement.item.as(ExpressionStmtSyntax.self)?.expression ?? statement.item.as(ExprSyntax.self)
        let ifExpression = expression?.as(IfExprSyntax.self)
        let body = ifExpression?.body.statements
        let exits: [SyntaxKind] = [.returnStmt, .throwStmt, .continueStmt, .breakStmt]
        guard let ifExpression, ifExpression.elseBody == nil, let body, body.count == 1, let only = body.first, exits.contains(only.item.kind) else {
            return nil
        }
        return ifExpression
    }

    var group: RuleGroup {
        .guardsAndCases
    }

    var section: String {
        "A case's condition is in its pattern"
    }
}
