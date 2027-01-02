import SwiftSyntax

/// No `!` after an optional, no `as!`, no `try!` and no implicitly unwrapped
/// optional. Where one can't fail, an allowance says why.
struct ForceUnwrap: Rule {
    func violations(in file: SourceFile, index: Index) -> [Violation] {
        let unwraps = file.nodes(ForceUnwrapExprSyntax.self).map(\.exclamationMark)
        let casts = file.nodes(AsExprSyntax.self).compactMap(\.questionOrExclamationMark)
        let tries = file.nodes(TryExprSyntax.self).compactMap(\.questionOrExclamationMark)
        let types = file.nodes(ImplicitlyUnwrappedOptionalTypeSyntax.self).map(\.exclamationMark)
        return (unwraps + casts + tries + types).filter { token in
            token.tokenKind == .exclamationMark
        }.map { token in
            self.violation(in: file, at: token.positionAfterSkippingLeadingTrivia, "no force unwrap: throw, return nil, or name the missing case with guard let")
        }
    }

    var group: RuleGroup {
        .optionals
    }

    var section: String {
        "Force unwrapping is allowed only very seldom"
    }
}
