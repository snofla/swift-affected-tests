import SwiftSyntax

/// Every stored property of every type is a `let`.
struct StoredLet: Rule {
    func violations(in file: SourceFile, index: Index) -> [Violation] {
        file.nodes(VariableDeclSyntax.self).filter { variable in
            variable.bindingSpecifier.tokenKind == .keyword(.var) && Self.isMember(variable) && variable.bindings.contains(where: \.isStored)
        }.map { variable in
            self.violation(in: file, at: variable.bindingSpecifier.positionAfterSkippingLeadingTrivia, "a stored property is a let: a change makes a new value")
        }
    }

    /// Whether the variable is a member of a type other than a protocol.
    static func isMember(_ variable: VariableDeclSyntax) -> Bool {
        let group = Syntax(variable).ancestors.first { node in
            node.isProtocol((any DeclGroupSyntax).self)
        }
        return variable.parent?.is(MemberBlockItemSyntax.self) == true && group?.is(ProtocolDeclSyntax.self) == false
    }

    var group: RuleGroup {
        .declarations
    }

    var section: String {
        "A stored property is a `let`, set by an initializer the type writes out"
    }
}
