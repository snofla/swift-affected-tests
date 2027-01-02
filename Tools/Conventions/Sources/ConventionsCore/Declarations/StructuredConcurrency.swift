import SwiftSyntax

/// Concurrency is structured, and safety is never asserted: no `Task { }`,
/// `Task.detached` or `DispatchQueue`, no `@unchecked`, no
/// `nonisolated(unsafe)` and no `@preconcurrency`.
struct StructuredConcurrency: Rule {
    func violations(in file: SourceFile, index: Index) -> [Violation] {
        let tasks = file.nodes(FunctionCallExprSyntax.self).filter { call in
            let callee = call.calledExpression.trimmedDescription
            return callee == "Task" || callee == "Task.detached"
        }.map { call in
            self.violation(in: file, at: call.positionAfterSkippingLeadingTrivia, "no unstructured task: use async let or a task group")
        }
        let queues = file.tokens.filter { token in
            token.tokenKind == .identifier("DispatchQueue")
        }.map { token in
            self.violation(in: file, at: token.positionAfterSkippingLeadingTrivia, "no DispatchQueue: use structured concurrency")
        }
        let attributes = file.nodes(AttributeSyntax.self).filter { attribute in
            ["unchecked", "preconcurrency"].contains(attribute.attributeName.trimmedDescription)
        }.map { attribute in
            self.violation(in: file, at: attribute.positionAfterSkippingLeadingTrivia, "no \(attribute.trimmedDescription): safety is never asserted")
        }
        let unsafe = file.nodes(DeclModifierSyntax.self).filter { modifier in
            modifier.name.tokenKind == .keyword(.nonisolated) && modifier.detail?.detail.text == "unsafe"
        }.map { modifier in
            self.violation(in: file, at: modifier.positionAfterSkippingLeadingTrivia, "no nonisolated(unsafe): safety is never asserted")
        }
        return tasks + queues + attributes + unsafe
    }

    var group: RuleGroup {
        .declarations
    }

    var section: String {
        "Concurrency is structured, and safety is never asserted"
    }
}
