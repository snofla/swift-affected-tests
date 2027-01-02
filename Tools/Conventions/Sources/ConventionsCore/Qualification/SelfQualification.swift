import SwiftSyntax

/// A member is written with `self.`, a static one with `Self.`.
///
/// Best effort: a bare name is a violation when the type around it, or one of
/// its extensions among the checked files, declares a property or a method
/// of that name, and no parameter, local or pattern around the use binds it.
/// Members a type gets from a protocol, a superclass or an unchecked file
/// aren't known.
struct SelfQualification: Rule {
    /// The member a use of a name is inside: a property, method or
    /// initializer of a type.
    struct Member {
        init(declaration: Syntax, type: String, isStatic: Bool) {
            self.declaration = declaration
            self.type = type
            self.isStatic = isStatic
        }

        let declaration: Syntax
        /// The type's name, as `Index.name(of:)` gives it.
        let type: String
        let isStatic: Bool
    }

    func violations(in file: SourceFile, index: Index) -> [Violation] {
        file.nodes(DeclReferenceExprSyntax.self).filter(Self.isBare).compactMap { reference in
            self.violation(for: reference, in: file, index: index)
        }
    }

    func violation(for reference: DeclReferenceExprSyntax, in file: SourceFile, index: Index) -> Violation? {
        let name = reference.baseName.text
        let member = Self.member(around: reference)
        let members = member.flatMap { member in index.members[index.key(ofName: member.type, in: file.module)] }
        guard let member, let members, let qualifier = Self.qualifier(of: name, in: members, isStatic: member.isStatic) else {
            return nil
        }
        guard !Self.localNames(around: reference, upTo: member.declaration).contains(name) else {
            return nil
        }
        return self.violation(in: file, at: reference.positionAfterSkippingLeadingTrivia, "write \(qualifier).\(name): a member is always qualified")
    }

    /// Whether the reference is a plain name, not the member of an
    /// expression or a key path, nor `self` or `$0`.
    static func isBare(_ reference: DeclReferenceExprSyntax) -> Bool {
        let parent = reference.parent
        let isMemberName = parent?.as(MemberAccessExprSyntax.self)?.declName.id == reference.id
        let isKeyPath = parent?.is(KeyPathPropertyComponentSyntax.self) ?? false
        let isIdentifier = if case .identifier = reference.baseName.tokenKind {
            true
        } else {
            false
        }
        return isIdentifier && !isMemberName && !isKeyPath
    }

    /// The member declaration around a node: the nearest declaration that
    /// stands in a type's member block.
    static func member(around node: some SyntaxProtocol) -> Member? {
        let declaration = Syntax(node).ancestors.first { ancestor in
            ancestor.parent?.is(MemberBlockItemSyntax.self) == true
        }
        let group = declaration?.ancestors.lazy.compactMap { ancestor in
            ancestor.asProtocol((any DeclGroupSyntax).self)
        }.first
        guard let declaration, let group else {
            return nil
        }
        let isStatic = declaration.asProtocol((any WithModifiersSyntax).self)?.modifiers.isStatic ?? false
        return Member(declaration: declaration, type: Index.name(of: group), isStatic: isStatic)
    }

    /// `self` or `Self` for a member's name, or nil when it isn't one.
    static func qualifier(of name: String, in members: Index.Members, isStatic: Bool) -> String? {
        if !isStatic && members.instance.contains(name) {
            "self"
        } else if members.statics.contains(name) {
            "Self"
        } else {
            nil
        }
    }

    /// The names that the code around a node binds, up to its member: the
    /// parameters, the locals of the blocks around it, and what the
    /// conditions and patterns around it bind. A local declared after the
    /// use counts too, which can only hide a violation.
    static func localNames(around node: some SyntaxProtocol, upTo member: Syntax) -> Set<String> {
        let ancestors = Syntax(node).ancestors
        let scope = ancestors.prefix { ancestor in ancestor.id != member.id } + [member]
        return Set(scope.flatMap(Self.names(boundBy:)))
    }

    static func names(boundBy node: Syntax) -> [String] {
        if let function = node.as(FunctionDeclSyntax.self) {
            Self.names(of: function.signature.parameterClause.parameters)
        } else if let initializer = node.as(InitializerDeclSyntax.self) {
            Self.names(of: initializer.signature.parameterClause.parameters)
        } else if let subscriptDeclaration = node.as(SubscriptDeclSyntax.self) {
            Self.names(of: subscriptDeclaration.parameterClause.parameters)
        } else if let closure = node.as(ClosureExprSyntax.self) {
            Self.names(of: closure)
        } else if let accessor = node.as(AccessorDeclSyntax.self) {
            [accessor.parameters?.name.text ?? "newValue", "oldValue"]
        } else if let statements = node.as(CodeBlockItemListSyntax.self) {
            statements.flatMap(Self.names(declaredBy:))
        } else if let ifExpression = node.as(IfExprSyntax.self) {
            ifExpression.conditions.boundNames
        } else if let whileStatement = node.as(WhileStmtSyntax.self) {
            whileStatement.conditions.boundNames
        } else if let guardStatement = node.as(GuardStmtSyntax.self) {
            guardStatement.conditions.boundNames
        } else if let forStatement = node.as(ForStmtSyntax.self) {
            forStatement.pattern.boundNames
        } else if let switchCase = node.as(SwitchCaseSyntax.self) {
            switchCase.label.boundNames
        } else if let catchClause = node.as(CatchClauseSyntax.self) {
            catchClause.catchItems.isEmpty ? ["error"] : catchClause.catchItems.boundNames
        } else {
            []
        }
    }

    static func names(of parameters: FunctionParameterListSyntax) -> [String] {
        parameters.map { parameter in
            (parameter.secondName ?? parameter.firstName).text
        }
    }

    static func names(of closure: ClosureExprSyntax) -> [String] {
        let captures = closure.signature?.capture?.items.map(\.name.text) ?? []
        let parameters: [String] = switch closure.signature?.parameterClause {
        case .simpleInput(let list):
            list.map(\.name.text)
        case .parameterClause(let clause):
            clause.parameters.map { parameter in
                (parameter.secondName ?? parameter.firstName).text
            }
        case nil:
            []
        }
        return captures + parameters
    }

    /// The names a statement declares in its block: a variable's, a local
    /// function's, or what a guard's conditions bind.
    static func names(declaredBy statement: CodeBlockItemSyntax) -> [String] {
        if let variable = statement.item.as(VariableDeclSyntax.self) {
            variable.bindings.flatMap(\.pattern.boundNames)
        } else if let function = statement.item.as(FunctionDeclSyntax.self) {
            [function.name.text]
        } else if let guardStatement = statement.item.as(GuardStmtSyntax.self) {
            guardStatement.conditions.boundNames
        } else {
            []
        }
    }

    var group: RuleGroup {
        .qualification
    }

    var section: String {
        "A member is always qualified"
    }
}
