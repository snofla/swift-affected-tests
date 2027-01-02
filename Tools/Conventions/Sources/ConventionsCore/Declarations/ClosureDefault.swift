import SwiftSyntax

/// A closure parameter a caller may leave out is optional, `nil` by default:
/// a closure is never a parameter's default value.
struct ClosureDefault: Rule {
    func violations(in file: SourceFile, index: Index) -> [Violation] {
        file.nodes(FunctionParameterSyntax.self).filter { parameter in
            let value = parameter.defaultValue?.value
            return parameter.type.isFunction && value != nil && value?.is(NilLiteralExprSyntax.self) == false
        }.map { parameter in
            self.violation(in: file, at: parameter.positionAfterSkippingLeadingTrivia, "a closure parameter is optional, nil by default, and the body supplies the default")
        }
    }

    var group: RuleGroup {
        .declarations
    }

    var section: String {
        "A closure parameter is optional, and the body supplies the default"
    }
}
