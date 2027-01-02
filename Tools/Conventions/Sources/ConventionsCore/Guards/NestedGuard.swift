import SwiftSyntax

/// A guard is never inside an `if`, another guard's else or a `case`.
struct NestedGuard: Rule {
    func violations(in file: SourceFile, index: Index) -> [Violation] {
        file.nodes(GuardStmtSyntax.self).compactMap { guardStatement in
            guard case .conditional(let place) = Scope(around: guardStatement) else {
                return nil
            }
            let message = place == "a case" ? "a guard in a case: put the condition in the case's pattern" : "a guard inside \(place): a guard states a precondition of its function"
            return self.violation(in: file, at: guardStatement.positionAfterSkippingLeadingTrivia, message)
        }
    }

    var group: RuleGroup {
        .guardsAndCases
    }

    var section: String {
        "A guard is never nested inside another conditional"
    }
}
