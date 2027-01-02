import SwiftSyntax

/// A case's body starts on the line after its pattern.
struct CaseBody: Rule {
    func findings(in file: SourceFile, index: Index) -> [Finding] {
        file.nodes(SwitchCaseSyntax.self).compactMap(\.statements.first).filter { statement in
            !statement.startsLine
        }.map { statement in
            self.finding(in: file, at: statement.positionAfterSkippingLeadingTrivia, "start a case's body on the line after its pattern")
        }
    }

    var group: RuleGroup {
        .layout
    }

    var section: String {
        "A case's body is on a line of its own"
    }
}
