import SwiftSyntax

/// A comment about a case goes on the line after its pattern, inside its
/// body: not above the `case`, and not after its colon.
struct CaseComment: Rule {
    func violations(in file: SourceFile, index: Index) -> [Violation] {
        file.nodes(SwitchCaseSyntax.self).filter { switchCase in
            switchCase.leadingTrivia.hasComment || Self.colon(of: switchCase).trailingTrivia.hasComment
        }.map { switchCase in
            self.violation(in: file, at: switchCase.positionAfterSkippingLeadingTrivia, "put a case's comment on the line after its pattern, inside its body")
        }
    }

    static func colon(of switchCase: SwitchCaseSyntax) -> TokenSyntax {
        switch switchCase.label {
        case .case(let label):
            label.colon
        case .default(let label):
            label.colon
        }
    }

    var group: RuleGroup {
        .layout
    }

    var section: String {
        "A case's comment follows its pattern"
    }
}
