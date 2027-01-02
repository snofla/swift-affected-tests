import SwiftSyntax

/// A switch whose every case switches on the same value is one switch on a
/// tuple of both, as SwiftLint's proposed `unnest_switches_using_tuple` asks
/// (realm/SwiftLint#6081).
struct NestedSwitch: Rule {
    func violations(in file: SourceFile, index: Index) -> [Violation] {
        file.nodes(SwitchExprSyntax.self).compactMap { outer in
            Self.nestedSubject(of: outer).map { subject in
                self.violation(in: file, at: outer.positionAfterSkippingLeadingTrivia, "switch once, on (\(outer.subject.trimmedDescription), \(subject)), rather than on \(subject) in every case")
            }
        }
    }

    /// The value every case of the switch switches on; nil when a case
    /// doesn't, switches on another value, or binds the value itself.
    static func nestedSubject(of outer: SwitchExprSyntax) -> String? {
        let subjects = outer.cases.map { element in
            element.as(SwitchCaseSyntax.self).flatMap(Self.nestedSubject(in:))
        }
        guard Set(subjects).count == 1, let subject = subjects.first ?? nil else {
            return nil
        }
        return subject
    }

    /// The value of the one switch among the case's statements; nil when
    /// there is none, or more than one, or its value is no name or member,
    /// or the case binds that name before it, in its pattern or a statement.
    static func nestedSubject(in switchCase: SwitchCaseSyntax) -> String? {
        let statements = Array(switchCase.statements)
        let positions = statements.indices.filter { position in
            Self.switchStatement(statements[position]) != nil
        }
        guard positions.count == 1, let position = positions.first, let inner = Self.switchStatement(statements[position]), let name = Self.rootName(of: inner.subject) else {
            return nil
        }
        let bound = switchCase.label.boundNames + statements[..<position].flatMap(\.boundNames)
        return bound.contains(name) ? nil : inner.subject.trimmedDescription
    }

    /// The statement as a switch, when it is one.
    static func switchStatement(_ statement: CodeBlockItemSyntax) -> SwitchExprSyntax? {
        let expression = statement.item.as(ExpressionStmtSyntax.self)?.expression ?? statement.item.as(ExprSyntax.self)
        return expression?.as(SwitchExprSyntax.self)
    }

    /// The name a reference starts with, as `b` in `b` and `self` in
    /// `self.kind`; nil for any other expression, such as a call or a tuple.
    static func rootName(of expression: ExprSyntax) -> String? {
        if let reference = expression.as(DeclReferenceExprSyntax.self) {
            reference.baseName.text
        } else if let member = expression.as(MemberAccessExprSyntax.self), let base = member.base {
            Self.rootName(of: base)
        } else {
            nil
        }
    }

    var group: RuleGroup {
        .guardsAndCases
    }

    var section: String {
        "A switch in every case on the same value is one switch on a tuple"
    }
}
